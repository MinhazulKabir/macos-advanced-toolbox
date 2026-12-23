import Foundation

struct OllaToolExecutionResult {
    let ok: Bool
    let output: String
    let mutatedWorkspace: Bool
}

enum OllaAgentTools {
    static let mutatingTools: Set<String> = [
        "write_file",
        "edit_file",
        "create_directory",
        "move_or_rename",
        "delete_path",
        "run_command"
    ]

    private static let catastrophicPatterns: [String] = [
        "rm\\s+-rf\\s+/($|\\s)",
        "rm\\s+-rf\\s+~($|\\s|/)",
        "rm\\s+-rf\\s+\\*",
        ":\\(\\)\\s*\\{\\s*:\\|:\\&\\s*\\};:",
        "\\bmkfs\\.",
        "\\bdd\\s+if=",
        "\\bdiskutil\\s+erase",
        "\\bshutdown\\b",
        "\\breboot\\b",
        "\\bhalt\\b"
    ]

    static let fallbackInstructions: String = """
    If your model does not support native function calling, you may invoke a tool by outputting a fenced block:
    ```tool_call
    {"name": "tool_name", "arguments": {"key": "value"}}
    ```
    Available tools: get_project_summary, list_files, read_file, write_file, edit_file, create_directory, move_or_rename, delete_path, search_files, run_command.
    """

    static var ollamaToolsSchema: [[String: Any]] {
        [
            toolDef(
                name: "get_project_summary",
                description: "Get active project folder overview, detected tech stack, file count, and top-level structure.",
                properties: [:],
                required: []
            ),
            toolDef(
                name: "list_files",
                description: "List files and folders inside the active project workspace.",
                properties: [
                    "path": ["type": "string", "description": "Relative directory path (empty or '.' for project root)."],
                    "max_depth": ["type": "integer", "description": "Maximum recursion depth (default 4)."]
                ],
                required: []
            ),
            toolDef(
                name: "read_file",
                description: "Read a text file in the active project workspace, optionally specifying line range.",
                properties: [
                    "path": ["type": "string", "description": "Relative file path inside project."],
                    "start_line": ["type": "integer", "description": "1-based start line (optional)."],
                    "end_line": ["type": "integer", "description": "1-based end line (optional)."]
                ],
                required: ["path"]
            ),
            toolDef(
                name: "write_file",
                description: "Create or overwrite a file in the active project workspace.",
                properties: [
                    "path": ["type": "string", "description": "Relative file path to create or overwrite."],
                    "content": ["type": "string", "description": "Full text content to write."]
                ],
                required: ["path", "content"]
            ),
            toolDef(
                name: "edit_file",
                description: "Surgically replace an exact substring in an existing file.",
                properties: [
                    "path": ["type": "string", "description": "Relative file path."],
                    "old_text": ["type": "string", "description": "Exact existing text to replace."],
                    "new_text": ["type": "string", "description": "Replacement text."]
                ],
                required: ["path", "old_text", "new_text"]
            ),
            toolDef(
                name: "create_directory",
                description: "Create a new directory (and parent directories if needed) in the active project.",
                properties: [
                    "path": ["type": "string", "description": "Relative directory path."]
                ],
                required: ["path"]
            ),
            toolDef(
                name: "move_or_rename",
                description: "Move or rename a file or folder inside the active project.",
                properties: [
                    "source": ["type": "string", "description": "Current relative path."],
                    "destination": ["type": "string", "description": "New relative path."]
                ],
                required: ["source", "destination"]
            ),
            toolDef(
                name: "delete_path",
                description: "Delete a file or directory inside the active project (cannot delete project root).",
                properties: [
                    "path": ["type": "string", "description": "Relative path to delete."]
                ],
                required: ["path"]
            ),
            toolDef(
                name: "search_files",
                description: "Search for a text substring across text files in the active project.",
                properties: [
                    "query": ["type": "string", "description": "Case-insensitive text to search for."],
                    "file_glob": ["type": "string", "description": "Optional filename extension or substring filter (e.g. '.swift', '.py')."]
                ],
                required: ["query"]
            ),
            toolDef(
                name: "run_command",
                description: "Run a shell command in the active project directory (build, test, git, scripts).",
                properties: [
                    "command": ["type": "string", "description": "Shell command to execute via /bin/zsh -lc."],
                    "timeout": ["type": "integer", "description": "Timeout in seconds (default 60, max 300)."]
                ],
                required: ["command"]
            )
        ]
    }

    private static func toolDef(
        name: String,
        description: String,
        properties: [String: [String: Any]],
        required: [String]
    ) -> [String: Any] {
        [
            "type": "function",
            "function": [
                "name": name,
                "description": description,
                "parameters": [
                    "type": "object",
                    "properties": properties,
                    "required": required
                ]
            ]
        ]
    }

    // MARK: - Path Safety

    static func resolveSafePath(workspace: String, relativePath: String) throws -> URL {
        let rootURL = URL(fileURLWithPath: workspace, isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
        let cleaned = relativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetURL: URL
        if cleaned.isEmpty || cleaned == "." {
            targetURL = rootURL
        } else if cleaned.hasPrefix("/") {
            targetURL = URL(fileURLWithPath: cleaned).standardizedFileURL.resolvingSymlinksInPath()
        } else {
            targetURL = rootURL.appendingPathComponent(cleaned).standardizedFileURL
        }
        let rootPath = rootURL.path
        let targetPath = targetURL.path
        if targetPath != rootPath && !targetPath.hasPrefix(rootPath + "/") {
            throw NSError(
                domain: "OllaAgentTools",
                code: 403,
                userInfo: [NSLocalizedDescriptionKey: "Access denied: path '\(relativePath)' escapes active project workspace."]
            )
        }
        return targetURL
    }

    // MARK: - Stack Detection & File Tree

    static func detectStack(workspace: String) -> String {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: workspace, isDirectory: true)
        guard let items = try? fm.contentsOfDirectory(atPath: root.path) else {
            return "General"
        }
        let set = Set(items)
        if set.contains("Package.swift") || items.contains(where: { $0.hasSuffix(".xcodeproj") || $0.hasSuffix(".swift") }) {
            return "Swift"
        }
        if set.contains("Cargo.toml") {
            return "Rust"
        }
        if set.contains("go.mod") {
            return "Go"
        }
        if set.contains("package.json") {
            return "Node.js / JavaScript"
        }
        if set.contains("pyproject.toml") || set.contains("requirements.txt") || set.contains("setup.py") || items.contains(where: { $0.hasSuffix(".py") }) {
            return "Python"
        }
        if set.contains("index.html") || items.contains(where: { $0.hasSuffix(".html") }) {
            return "Web (HTML/CSS/JS)"
        }
        return "General"
    }

    static func buildFileTree(workspace: String, maxDepth: Int = 5) -> [OllaFileNode] {
        let rootURL = URL(fileURLWithPath: workspace, isDirectory: true).standardizedFileURL
        return walkTree(dirURL: rootURL, rootPath: rootURL.path, depth: 0, maxDepth: maxDepth)
    }

    private static func walkTree(dirURL: URL, rootPath: String, depth: Int, maxDepth: Int) -> [OllaFileNode] {
        guard depth <= maxDepth else { return [] }
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        ) else {
            return []
        }

        var nodes: [OllaFileNode] = []
        for url in urls {
            let name = url.lastPathComponent
            if OllaConstants.ignoredDirs.contains(name) { continue }
            let vals = try? url.resourceValues(forKeys: [.isDirectoryKey])
            let isDir = vals?.isDirectory ?? false
            let fullPath = url.path
            let rel: String
            if fullPath.hasPrefix(rootPath + "/") {
                rel = String(fullPath.dropFirst(rootPath.count + 1))
            } else {
                rel = name
            }
            let children = isDir ? walkTree(dirURL: url, rootPath: rootPath, depth: depth + 1, maxDepth: maxDepth) : []
            nodes.append(OllaFileNode(name: name, relativePath: rel, fullPath: fullPath, isDirectory: isDir, children: children))
        }

        return nodes.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory {
                return lhs.isDirectory && !rhs.isDirectory
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    // MARK: - Catastrophic Command Guard

    static func isCatastrophicCommand(_ command: String) -> Bool {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        for pattern in catastrophicPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(location: 0, length: (trimmed as NSString).length)
                if regex.firstMatch(in: trimmed, range: range) != nil {
                    return true
                }
            }
        }
        return false
    }

    // MARK: - Shell Runner

    static func runShellCommand(workspace: String, command: String, timeoutSeconds: Int = 60) -> OllaToolExecutionResult {
        if isCatastrophicCommand(command) {
            return OllaToolExecutionResult(
                ok: false,
                output: "Blocked potentially catastrophic shell command for system safety: \(command)",
                mutatedWorkspace: false
            )
        }
        let clampedTimeout = max(5, min(300, timeoutSeconds))
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
        proc.arguments = ["-lc", command]
        proc.currentDirectoryURL = URL(fileURLWithPath: workspace, isDirectory: true)

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        var outData = Data()
        var errData = Data()
        let readGroup = DispatchGroup()

        readGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            readGroup.leave()
        }
        readGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            readGroup.leave()
        }

        do {
            try proc.run()
        } catch {
            return OllaToolExecutionResult(ok: false, output: "Failed to launch command: \(error.localizedDescription)", mutatedWorkspace: false)
        }

        let waitSem = DispatchSemaphore(value: 0)
        proc.terminationHandler = { _ in
            waitSem.signal()
        }

        let timedOut = waitSem.wait(timeout: .now() + .seconds(clampedTimeout)) == .timedOut
        if timedOut {
            proc.terminate()
            _ = waitSem.wait(timeout: .now() + .seconds(2))
        }
        _ = readGroup.wait(timeout: .now() + .seconds(2))

        let stdoutStr = String(data: outData, encoding: .utf8) ?? ""
        let stderrStr = String(data: errData, encoding: .utf8) ?? ""
        var combined = ""
        if !stdoutStr.isEmpty { combined += stdoutStr }
        if !stderrStr.isEmpty {
            if !combined.isEmpty { combined += "\n" }
            combined += stderrStr
        }
        if combined.count > 16000 {
            combined = String(combined.prefix(16000)) + "\n... (output truncated)"
        }
        if timedOut {
            return OllaToolExecutionResult(
                ok: false,
                output: "Command timed out after \(clampedTimeout)s.\n\(combined)",
                mutatedWorkspace: true
            )
        }
        let exitCode = proc.terminationStatus
        let header = "Exit code: \(exitCode)\n"
        return OllaToolExecutionResult(
            ok: exitCode == 0,
            output: header + (combined.isEmpty ? "(no output)" : combined),
            mutatedWorkspace: true
        )
    }

    // MARK: - Live Project Snapshot (Auto-Injected for Full-Access Agent)

    static func buildLiveProjectContext(workspace: String) -> String {
        let stack = detectStack(workspace: workspace)
        let tree = buildFileTree(workspace: workspace, maxDepth: 4)
        var paths: [String] = []
        func collect(_ nodes: [OllaFileNode]) {
            for n in nodes {
                if paths.count >= 120 { return }
                paths.append(n.isDirectory ? "\(n.relativePath)/" : n.relativePath)
                if n.isDirectory { collect(n.children) }
            }
        }
        collect(tree)
        let treeText = paths.isEmpty ? "(empty project folder)" : paths.joined(separator: "\n")
        return """
        ACTIVE PROJECT WORKSPACE (FULL ACCESS ENABLED):
        - Path: \(workspace)
        - Detected Stack: \(stack)
        - Project Files (\(paths.count) shown):
        \(treeText)

        IMPORTANT AGENT RULES:
        - You have FULL READ/WRITE/EXECUTE access to this project folder.
        - Actually USE tools (read_file, write_file, edit_file, create_directory, move_or_rename, delete_path, search_files, run_command) to perform the user's request directly on disk.
        - Never only describe changes when you can write/edit files and run build/test commands yourself.
        """
    }

    private static func strArg(_ args: [String: Any], _ keys: [String]) -> String? {
        for k in keys {
            if let v = args[k] as? String, !v.isEmpty {
                return v
            }
        }
        return nil
    }

    private static func intArg(_ args: [String: Any], _ keys: [String], defaultVal: Int) -> Int {
        for k in keys {
            if let v = args[k] as? Int { return v }
            if let n = args[k] as? NSNumber { return n.intValue }
            if let s = args[k] as? String, let v = Int(s) { return v }
        }
        return defaultVal
    }

    // MARK: - Execute Tool Dispatch

    static func execute(tool: String, arguments: [String: Any], workspace: String) -> OllaToolExecutionResult {
        do {
            switch tool {
            case "get_project_summary":
                let stack = detectStack(workspace: workspace)
                let tree = buildFileTree(workspace: workspace, maxDepth: 3)
                var flat: [String] = []
                func collect(_ nodes: [OllaFileNode], limit: Int) {
                    for n in nodes {
                        if flat.count >= limit { return }
                        flat.append(n.isDirectory ? "\(n.relativePath)/" : n.relativePath)
                        if n.isDirectory { collect(n.children, limit: limit) }
                    }
                }
                collect(tree, limit: 150)
                let out = """
                Project Path: \(workspace)
                Detected Stack: \(stack)
                Entries shown: \(flat.count)
                Files:
                \(flat.joined(separator: "\n"))
                """
                return OllaToolExecutionResult(ok: true, output: out, mutatedWorkspace: false)

            case "list_files":
                let rel = strArg(arguments, ["path", "dir", "directory", "folder"]) ?? ""
                let depth = intArg(arguments, ["max_depth", "depth"], defaultVal: 4)
                let target = try resolveSafePath(workspace: workspace, relativePath: rel)
                let nodes = walkTree(dirURL: target, rootPath: URL(fileURLWithPath: workspace).standardizedFileURL.path, depth: 0, maxDepth: max(1, min(8, depth)))
                var lines: [String] = []
                func dump(_ list: [OllaFileNode]) {
                    for n in list {
                        if lines.count >= 400 { return }
                        lines.append(n.isDirectory ? "\(n.relativePath)/" : n.relativePath)
                        if n.isDirectory { dump(n.children) }
                    }
                }
                dump(nodes)
                return OllaToolExecutionResult(
                    ok: true,
                    output: lines.isEmpty ? "(empty directory)" : lines.joined(separator: "\n"),
                    mutatedWorkspace: false
                )

            case "read_file":
                guard let path = strArg(arguments, ["path", "file_path", "filepath", "filename", "file"]) else {
                    return OllaToolExecutionResult(ok: false, output: "Missing required argument: path", mutatedWorkspace: false)
                }
                let url = try resolveSafePath(workspace: workspace, relativePath: path)
                let text = try String(contentsOf: url, encoding: .utf8)
                let allLines = text.components(separatedBy: .newlines)
                let startLine = max(1, (arguments["start_line"] as? Int) ?? (arguments["start_line"] as? NSNumber)?.intValue ?? 1)
                let endLine = min(allLines.count, (arguments["end_line"] as? Int) ?? (arguments["end_line"] as? NSNumber)?.intValue ?? allLines.count)
                if startLine > endLine || allLines.isEmpty {
                    return OllaToolExecutionResult(ok: true, output: "(empty file)", mutatedWorkspace: false)
                }
                var numbered: [String] = []
                for idx in startLine...endLine {
                    numbered.append("\(idx): \(allLines[idx - 1])")
                }
                var out = numbered.joined(separator: "\n")
                if out.count > 24000 {
                    out = String(out.prefix(24000)) + "\n... (file truncated)"
                }
                return OllaToolExecutionResult(ok: true, output: out, mutatedWorkspace: false)

            case "write_file":
                guard let path = strArg(arguments, ["path", "file_path", "filepath", "filename", "file"]),
                      let content = (arguments["content"] as? String) ?? (arguments["text"] as? String) ?? (arguments["code"] as? String) else {
                    return OllaToolExecutionResult(ok: false, output: "Missing required arguments: path and content", mutatedWorkspace: false)
                }
                let url = try resolveSafePath(workspace: workspace, relativePath: path)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try content.write(to: url, atomically: true, encoding: .utf8)
                return OllaToolExecutionResult(ok: true, output: "Wrote \(content.utf8.count) bytes to \(path)", mutatedWorkspace: true)

            case "edit_file":
                guard let path = strArg(arguments, ["path", "file_path", "filepath", "filename", "file"]),
                      let oldText = (arguments["old_text"] as? String) ?? (arguments["old_string"] as? String) ?? (arguments["find"] as? String),
                      let newText = (arguments["new_text"] as? String) ?? (arguments["new_string"] as? String) ?? (arguments["replace"] as? String) else {
                    return OllaToolExecutionResult(ok: false, output: "Missing required arguments: path, old_text, new_text", mutatedWorkspace: false)
                }
                let url = try resolveSafePath(workspace: workspace, relativePath: path)
                let existing = try String(contentsOf: url, encoding: .utf8)
                guard let range = existing.range(of: oldText) else {
                    return OllaToolExecutionResult(ok: false, output: "Could not find exact old_text in \(path).", mutatedWorkspace: false)
                }
                let updated = existing.replacingCharacters(in: range, with: newText)
                try updated.write(to: url, atomically: true, encoding: .utf8)
                return OllaToolExecutionResult(ok: true, output: "Edited \(path) successfully.", mutatedWorkspace: true)

            case "create_directory":
                guard let path = strArg(arguments, ["path", "file_path", "filepath", "filename", "file"]) else {
                    return OllaToolExecutionResult(ok: false, output: "Missing required argument: path", mutatedWorkspace: false)
                }
                let url = try resolveSafePath(workspace: workspace, relativePath: path)
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                return OllaToolExecutionResult(ok: true, output: "Created directory \(path)", mutatedWorkspace: true)

            case "move_or_rename":
                guard let src = strArg(arguments, ["source", "src", "from", "old_path"]),
                      let dst = strArg(arguments, ["destination", "dst", "to", "new_path"]) else {
                    return OllaToolExecutionResult(ok: false, output: "Missing required arguments: source and destination", mutatedWorkspace: false)
                }
                let srcURL = try resolveSafePath(workspace: workspace, relativePath: src)
                let dstURL = try resolveSafePath(workspace: workspace, relativePath: dst)
                try FileManager.default.createDirectory(at: dstURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.moveItem(at: srcURL, to: dstURL)
                return OllaToolExecutionResult(ok: true, output: "Moved \(src) -> \(dst)", mutatedWorkspace: true)

            case "delete_path":
                guard let path = arguments["path"] as? String, !path.isEmpty, path != "." else {
                    return OllaToolExecutionResult(ok: false, output: "Cannot delete empty or project root path.", mutatedWorkspace: false)
                }
                let rootURL = URL(fileURLWithPath: workspace, isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
                let url = try resolveSafePath(workspace: workspace, relativePath: path)
                if url.path == rootURL.path {
                    return OllaToolExecutionResult(ok: false, output: "Refusing to delete project root directory.", mutatedWorkspace: false)
                }
                try FileManager.default.removeItem(at: url)
                return OllaToolExecutionResult(ok: true, output: "Deleted \(path)", mutatedWorkspace: true)

            case "search_files":
                guard let query = strArg(arguments, ["query", "pattern", "text", "search"]) else {
                    return OllaToolExecutionResult(ok: false, output: "Missing required argument: query", mutatedWorkspace: false)
                }
                let glob = ((arguments["file_glob"] as? String) ?? "").lowercased()
                let needle = query.lowercased()
                let tree = buildFileTree(workspace: workspace, maxDepth: 6)
                var matches: [String] = []
                func scan(_ nodes: [OllaFileNode]) {
                    for n in nodes {
                        if matches.count >= 80 { return }
                        if n.isDirectory {
                            scan(n.children)
                        } else {
                            if !glob.isEmpty && !n.name.lowercased().contains(glob.replacingOccurrences(of: "*", with: "")) {
                                continue
                            }
                            guard let attrs = try? FileManager.default.attributesOfItem(atPath: n.fullPath),
                                  let size = (attrs[.size] as? NSNumber)?.intValue,
                                  size <= 1_500_000,
                                  let content = try? String(contentsOfFile: n.fullPath, encoding: .utf8) else {
                                continue
                            }
                            let lines = content.components(separatedBy: .newlines)
                            for (idx, line) in lines.enumerated() {
                                if line.lowercased().contains(needle) {
                                    matches.append("\(n.relativePath):\(idx + 1): \(line.trimmingCharacters(in: .whitespaces))")
                                    if matches.count >= 80 { return }
                                }
                            }
                        }
                    }
                }
                scan(tree)
                return OllaToolExecutionResult(
                    ok: true,
                    output: matches.isEmpty ? "No matches for '\(query)'." : matches.joined(separator: "\n"),
                    mutatedWorkspace: false
                )

            case "run_command":
                guard let cmd = strArg(arguments, ["command", "cmd", "shell"]) else {
                    return OllaToolExecutionResult(ok: false, output: "Missing required argument: command", mutatedWorkspace: false)
                }
                let timeout = intArg(arguments, ["timeout", "timeout_seconds"], defaultVal: 60)
                return runShellCommand(workspace: workspace, command: cmd, timeoutSeconds: timeout)

            default:
                return OllaToolExecutionResult(ok: false, output: "Unknown tool: \(tool)", mutatedWorkspace: false)
            }
        } catch {
            return OllaToolExecutionResult(ok: false, output: "Tool error: \(error.localizedDescription)", mutatedWorkspace: false)
        }
    }

    // MARK: - Fallback Tool Call Parser

    private static let knownToolNames: Set<String> = [
        "get_project_summary", "list_files", "read_file", "write_file",
        "edit_file", "create_directory", "move_or_rename", "delete_path",
        "search_files", "run_command"
    ]

    static func parseFallbackToolCalls(from text: String) -> [OllamaToolCall] {
        let patterns = [
            "```tool_call\\s*([\\s\\S]*?)```",
            "<tool_call>\\s*([\\s\\S]*?)</tool_call>",
            "```json\\s*([\\s\\S]*?)```"
        ]
        let nsText = text as NSString
        var calls: [OllamaToolCall] = []
        for pat in patterns {
            guard let regex = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) else { continue }
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
            for match in matches {
                guard match.numberOfRanges > 1 else { continue }
                let jsonStr = nsText.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                guard let data = jsonStr.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    continue
                }
                let rawName = (obj["name"] as? String) ?? (obj["tool"] as? String) ?? ""
                guard knownToolNames.contains(rawName) else { continue }
                let args = (obj["arguments"] as? [String: Any]) ?? (obj["args"] as? [String: Any]) ?? (obj["parameters"] as? [String: Any]) ?? [:]
                calls.append(OllamaToolCall(name: rawName, arguments: args))
            }
            if !calls.isEmpty { break }
        }
        return calls
    }

    static func summarizeArguments(_ args: [String: Any]) -> String {
        if args.isEmpty { return "{}" }
        let pairs = args.keys.sorted().map { key -> String in
            let val = "\(args[key] ?? "")"
            let short = val.count > 64 ? String(val.prefix(64)) + "..." : val
            return "\(key)=\(short)"
        }
        return pairs.joined(separator: ", ")
    }
}
