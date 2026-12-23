import Foundation

enum OllamaClientError: LocalizedError {
    case invalidURL(String)
    case httpStatus(Int, String)
    case cancelled
    case network(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL(let url): return "Invalid Ollama server URL: \(url)"
        case .httpStatus(let code, let body): return "Ollama HTTP \(code): \(body)"
        case .cancelled: return "Request cancelled."
        case .network(let msg): return msg
        }
    }
}

struct OllamaToolCall {
    let name: String
    let arguments: [String: Any]
}

struct OllamaChatResponse {
    var content: String
    var thinking: String
    var toolCalls: [OllamaToolCall]
}

final class OllamaCancellationToken {
    private let lock = NSLock()
    private var _cancelled = false
    private var activeTask: URLSessionTask?

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _cancelled
    }

    func attach(_ task: URLSessionTask) {
        lock.lock()
        if _cancelled {
            lock.unlock()
            task.cancel()
            return
        }
        activeTask = task
        lock.unlock()
    }

    func cancel() {
        lock.lock()
        _cancelled = true
        let t = activeTask
        activeTask = nil
        lock.unlock()
        t?.cancel()
    }
}

final class OllamaClient {
    let baseURL: String

    init(baseURL: String) {
        var clean = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while clean.hasSuffix("/") {
            clean.removeLast()
        }
        self.baseURL = clean.isEmpty ? OllaConstants.defaultOllamaURL : clean
    }

    private func makeURL(_ path: String) throws -> URL {
        guard let url = URL(string: baseURL + path) else {
            throw OllamaClientError.invalidURL(baseURL + path)
        }
        return url
    }

    // MARK: - Version / Health

    func checkHealth(completion: @escaping (Bool, String) -> Void) {
        guard let url = try? makeURL("/api/version") else {
            completion(false, "Invalid URL")
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 4.0)
        req.httpMethod = "GET"
        URLSession.shared.dataTask(with: req) { data, response, error in
            if let error = error {
                completion(false, error.localizedDescription)
                return
            }
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let data = data else {
                completion(false, "Ollama server unreachable")
                return
            }
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let version = obj["version"] as? String {
                completion(true, version)
            } else {
                completion(true, "online")
            }
        }.resume()
    }

    // MARK: - List Local Models

    func listModels(completion: @escaping (Result<[OllaLocalModel], Error>) -> Void) {
        let url: URL
        do {
            url = try makeURL("/api/tags")
        } catch {
            completion(.failure(error))
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 8.0)
        req.httpMethod = "GET"
        URLSession.shared.dataTask(with: req) { data, response, error in
            if let error = error {
                completion(.failure(OllamaClientError.network(error.localizedDescription)))
                return
            }
            guard let http = response as? HTTPURLResponse, let data = data else {
                completion(.failure(OllamaClientError.network("No response from Ollama.")))
                return
            }
            guard (200..<300).contains(http.statusCode) else {
                let body = String(data: data, encoding: .utf8) ?? ""
                completion(.failure(OllamaClientError.httpStatus(http.statusCode, body)))
                return
            }
            do {
                guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let rawModels = root["models"] as? [[String: Any]] else {
                    completion(.success([]))
                    return
                }
                let models: [OllaLocalModel] = rawModels.compactMap { item in
                    guard let name = item["name"] as? String else { return nil }
                    let size = (item["size"] as? NSNumber)?.int64Value ?? 0
                    let modified = item["modified_at"] as? String ?? ""
                    let details = item["details"] as? [String: Any]
                    let param = details?["parameter_size"] as? String ?? ""
                    let quant = details?["quantization_level"] as? String ?? ""
                    return OllaLocalModel(
                        name: name,
                        sizeBytes: size,
                        modifiedAt: modified,
                        parameterSize: param,
                        quantization: quant
                    )
                }.sorted { lhs, rhs in
                    lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                }
                completion(.success(models))
            } catch {
                completion(.failure(error))
            }
        }.resume()
    }

    // MARK: - Delete Model

    func deleteModel(name: String, completion: @escaping (Result<Void, Error>) -> Void) {
        let url: URL
        do {
            url = try makeURL("/api/delete")
        } catch {
            completion(.failure(error))
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 20.0)
        req.httpMethod = "DELETE"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["name": name])

        URLSession.shared.dataTask(with: req) { data, response, error in
            if let error = error {
                completion(.failure(OllamaClientError.network(error.localizedDescription)))
                return
            }
            guard let http = response as? HTTPURLResponse else {
                completion(.failure(OllamaClientError.network("No response from Ollama.")))
                return
            }
            if (200..<300).contains(http.statusCode) {
                completion(.success(()))
            } else {
                let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                completion(.failure(OllamaClientError.httpStatus(http.statusCode, body)))
            }
        }.resume()
    }

    // MARK: - Pull Model (Streaming NDJSON)

    func pullModel(
        name: String,
        token: OllamaCancellationToken,
        onProgress: @escaping (String, Double?) -> Void,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        let url: URL
        do {
            url = try makeURL("/api/pull")
        } catch {
            completion(.failure(error))
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 3600.0)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["name": name, "stream": true])

        let delegate = NDJSONStreamDelegate(
            onLine: { obj in
                if let err = obj["error"] as? String {
                    onProgress("Error: \(err)", nil)
                    return
                }
                let status = obj["status"] as? String ?? "Pulling..."
                if let total = (obj["total"] as? NSNumber)?.doubleValue,
                   let completed = (obj["completed"] as? NSNumber)?.doubleValue,
                   total > 0 {
                    let frac = min(1.0, max(0.0, completed / total))
                    let pct = Int(round(frac * 100))
                    onProgress("\(status) (\(pct)%)", frac)
                } else {
                    onProgress(status, nil)
                }
            },
            onComplete: { result in
                completion(result)
            }
        )
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 3600
        config.timeoutIntervalForResource = 3600
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        let task = session.dataTask(with: req)
        token.attach(task)
        task.resume()
        session.finishTasksAndInvalidate()
    }

    // MARK: - Chat Streaming (Synchronous blocking helper for background Agent/Chat thread)

    func streamChatSync(
        model: String,
        messages: [[String: Any]],
        tools: [[String: Any]]?,
        temperature: Double,
        numCtx: Int,
        token: OllamaCancellationToken,
        onDelta: @escaping (_ contentDelta: String, _ thinkingDelta: String) -> Void
    ) throws -> OllamaChatResponse {
        if token.isCancelled {
            throw OllamaClientError.cancelled
        }
        let url = try makeURL("/api/chat")
        var payload: [String: Any] = [
            "model": model,
            "messages": messages,
            "stream": true,
            "options": [
                "temperature": temperature,
                "num_ctx": numCtx
            ]
        ]
        if let tools = tools, !tools.isEmpty {
            payload["tools"] = tools
        }

        var req = URLRequest(url: url, timeoutInterval: 600.0)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let semaphore = DispatchSemaphore(value: 0)
        var accContent = ""
        var accThinking = ""
        var accToolCalls: [OllamaToolCall] = []
        var streamError: Error?

        let delegate = NDJSONStreamDelegate(
            onLine: { obj in
                if let errStr = obj["error"] as? String {
                    streamError = OllamaClientError.network(errStr)
                    return
                }
                if let msg = obj["message"] as? [String: Any] {
                    let cDelta = msg["content"] as? String ?? ""
                    let tDelta = msg["thinking"] as? String ?? ""
                    if !cDelta.isEmpty || !tDelta.isEmpty {
                        accContent += cDelta
                        accThinking += tDelta
                        onDelta(cDelta, tDelta)
                    }
                    if let rawCalls = msg["tool_calls"] as? [[String: Any]] {
                        for call in rawCalls {
                            if let fn = call["function"] as? [String: Any],
                               let name = fn["name"] as? String {
                                let args: [String: Any]
                                if let dict = fn["arguments"] as? [String: Any] {
                                    args = dict
                                } else if let argStr = fn["arguments"] as? String,
                                          let argData = argStr.data(using: .utf8),
                                          let parsed = try? JSONSerialization.jsonObject(with: argData) as? [String: Any] {
                                    args = parsed
                                } else {
                                    args = [:]
                                }
                                accToolCalls.append(OllamaToolCall(name: name, arguments: args))
                            }
                        }
                    }
                }
            },
            onComplete: { result in
                if case .failure(let err) = result, streamError == nil {
                    streamError = err
                }
                semaphore.signal()
            }
        )

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 600
        config.timeoutIntervalForResource = 3600
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        let task = session.dataTask(with: req)
        token.attach(task)
        task.resume()
        session.finishTasksAndInvalidate()

        semaphore.wait()

        if token.isCancelled {
            throw OllamaClientError.cancelled
        }
        if let err = streamError {
            throw err
        }

        // Also extract inline <think>...</think> blocks if model emitted them in content
        let split = Self.extractThinkBlocks(from: accContent)
        let finalThinking: String
        if !split.thinking.isEmpty && !accThinking.isEmpty {
            finalThinking = accThinking + "\n\n" + split.thinking
        } else if !split.thinking.isEmpty {
            finalThinking = split.thinking
        } else {
            finalThinking = accThinking
        }

        return OllamaChatResponse(
            content: split.cleanedContent,
            thinking: finalThinking,
            toolCalls: accToolCalls
        )
    }

    static func extractThinkBlocks(from text: String) -> (thinking: String, cleanedContent: String) {
        guard let regex = try? NSRegularExpression(pattern: "<think>([\\s\\S]*?)</think>", options: [.caseInsensitive]) else {
            return ("", text)
        }
        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        if matches.isEmpty {
            return ("", text)
        }
        var parts: [String] = []
        for match in matches {
            if match.numberOfRanges > 1 {
                let inner = nsText.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !inner.isEmpty {
                    parts.append(inner)
                }
            }
        }
        let cleaned = regex.stringByReplacingMatches(
            in: text,
            range: NSRange(location: 0, length: nsText.length),
            withTemplate: ""
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        return (parts.joined(separator: "\n\n"), cleaned)
    }

    // MARK: - Start Local Ollama Process

    static func startLocalOllama(completion: @escaping (Bool, String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            // Try opening Ollama.app first if installed
            if FileManager.default.fileExists(atPath: "/Applications/Ollama.app") {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                proc.arguments = ["-a", "Ollama"]
                try? proc.run()
                proc.waitUntilExit()
                Thread.sleep(forTimeInterval: 1.5)
                completion(true, "Launched Ollama.app")
                return
            }
            // Fallback: spawn `ollama serve` in background via /bin/zsh
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
            proc.arguments = ["-lc", "nohup ollama serve >/tmp/localaiolla-ollama.log 2>&1 &"]
            do {
                try proc.run()
                proc.waitUntilExit()
                Thread.sleep(forTimeInterval: 1.5)
                completion(true, "Started ollama serve")
            } catch {
                completion(false, "Could not start Ollama: \(error.localizedDescription)")
            }
        }
    }
}

// MARK: - NDJSON URLSession Delegate

private final class NDJSONStreamDelegate: NSObject, URLSessionDataDelegate {
    private let onLine: ([String: Any]) -> Void
    private let onComplete: (Result<Void, Error>) -> Void
    private var buffer = Data()
    private var statusCode: Int = 200
    private var errorBody = Data()
    private var completed = false

    init(onLine: @escaping ([String: Any]) -> Void, onComplete: @escaping (Result<Void, Error>) -> Void) {
        self.onLine = onLine
        self.onComplete = onComplete
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        if let http = response as? HTTPURLResponse {
            statusCode = http.statusCode
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        if statusCode >= 400 {
            errorBody.append(data)
            return
        }
        buffer.append(data)
        while let newlineRange = buffer.range(of: Data([0x0A])) {
            let lineData = buffer.subdata(in: 0..<newlineRange.lowerBound)
            buffer.removeSubrange(0..<newlineRange.upperBound)
            parseLine(lineData)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard !completed else { return }
        completed = true
        if !buffer.isEmpty && statusCode < 400 {
            parseLine(buffer)
            buffer.removeAll()
        }
        if let nsErr = error as NSError? {
            if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
                onComplete(.failure(OllamaClientError.cancelled))
            } else {
                onComplete(.failure(OllamaClientError.network(nsErr.localizedDescription)))
            }
            return
        }
        if statusCode >= 400 {
            let body = String(data: errorBody, encoding: .utf8) ?? ""
            onComplete(.failure(OllamaClientError.httpStatus(statusCode, body)))
            return
        }
        onComplete(.success(()))
    }

    private func parseLine(_ data: Data) {
        guard !data.isEmpty,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        onLine(obj)
    }
}
