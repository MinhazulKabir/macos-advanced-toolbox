import Foundation
import WebKit
import CryptoKit

struct ArchiveError: LocalizedError {
    let reason: String
    init(_ reason: String) { self.reason = reason }
    var errorDescription: String? { reason }
}

struct ArchiveOptions {
    let root: URL
    let pages: Int
    let depth: Int
    let delay: Int
    let cdns: [String]

    var identity: String {
        let seed = [root.absoluteString, String(pages), String(depth), cdns.sorted().joined(separator:",")].joined(separator:"\n")
        return SHA256.hash(data: Data(seed.utf8)).prefix(10).map { String(format:"%02x",$0) }.joined()
    }
    func allows(_ url: URL, page: Bool) -> Bool {
        guard let host = url.host?.lowercased(), url.user == nil, url.password == nil,
              url.scheme == "https" || url.scheme == "http" else { return false }
        if sameOrigin(url,root) { return true }
        return !page && url.scheme == "https" && (url.port ?? 443) == 443 && cdns.contains(host)
    }
}

func sameOrigin(_ a: URL, _ b: URL) -> Bool {
    func port(_ u: URL) -> Int { u.port ?? (u.scheme == "https" ? 443 : 80) }
    return a.scheme == b.scheme && a.host?.lowercased() == b.host?.lowercased() && port(a) == port(b)
}

private final class RedirectGuard: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let first = task.originalRequest?.url, let next = request.url, sameOrigin(first,next),
              next.user == nil, next.password == nil,
              next.absoluteString.range(of: #"(?i)(logout|signout|delete|unsubscribe|destroy|remove|revoke)"#, options:.regularExpression) == nil
        else { completionHandler(nil); return }
        completionHandler(request)
    }
}

private struct Entry: Codable {
    let url: String
    let file: String
    let page: Bool
    let depth: Int
    var bytes: Int? = nil
    var failed: Bool? = nil
}
private struct Checkpoint: Codable {
    let id: String
    var items: [Entry]
    var skipped = 0
}
private struct Converted: Decodable {
    let text: String
    let added: [Entry]
    let skipped: Int
}

@MainActor
final class MirrorEngine {
    let directory: URL
    let options: ArchiveOptions
    var paused = false
    var onUpdate: ((Double,String)->Void)?
    var onLog: ((String)->Void)?
    private let browser: WKWebView
    private let parser: WKWebView
    private let script: String
    private let fm = FileManager.default
    private var state: Checkpoint
    private let site: URLSession
    private let external: URLSession
    private var checkpoint: URL { directory.appendingPathComponent(".sitemirror-31.json") }

    init(options: ArchiveOptions, parent: URL, browser: WKWebView, fresh: Bool) throws {
        self.options = options
        self.browser = browser
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        parser = WKWebView(frame:.zero,configuration:config)
        let hash = options.identity
        let location = parent.appendingPathComponent("SiteMirror-" + hash, isDirectory:true)
        self.directory = location
        guard let js = Bundle.main.url(forResource:"Archive",withExtension:"js") else { throw ArchiveError("Archive.js is missing.") }
        script = try String(contentsOf:js,encoding:.utf8)
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 35
        cfg.timeoutIntervalForResource = 90
        cfg.urlCredentialStorage = nil
        cfg.urlCache = nil
        site = URLSession(configuration:cfg,delegate:RedirectGuard(),delegateQueue:nil)
        cfg.httpShouldSetCookies = false
        cfg.httpCookieStorage = nil
        external = URLSession(configuration:cfg,delegate:RedirectGuard(),delegateQueue:nil)
        state = Checkpoint(id:hash, items:[Entry(url:options.root.absoluteString,file:"index.html",page:true,depth:0)])
        if (try? fm.destinationOfSymbolicLink(atPath:location.path)) != nil { throw ArchiveError("Choose a non-linked archive folder.") }
        if fm.fileExists(atPath:location.path) {
            if fresh {
                let previous = parent.appendingPathComponent("SiteMirror-Previous-" + UUID().uuidString)
                guard fm.fileExists(atPath:checkpoint.path) else { throw ArchiveError("This folder already contains unrelated data.") }
                try fm.moveItem(at:location,to:previous)
            } else {
                guard (try? fm.destinationOfSymbolicLink(atPath:checkpoint.path)) == nil else { throw ArchiveError("Invalid checkpoint link.") }
                let saved = try JSONDecoder().decode(Checkpoint.self,from:Data(contentsOf:checkpoint))
                guard saved.id == hash, saved.items.first?.url == options.root.absoluteString,
                      saved.items.count <= 20000, saved.skipped >= 0, saved.skipped <= 1_000_000_000,
                      saved.items.filter({$0.page}).count <= options.pages else { throw ArchiveError("Unexpected archive. Use New archive.") }
                state = saved
                for (i,entry) in saved.items.enumerated() {
                    try validate(entry,index:i)
                    let file = location.appendingPathComponent(entry.file)
                    guard (try? fm.destinationOfSymbolicLink(atPath:file.path)) == nil else { throw ArchiveError("Linked files cannot be resumed.") }
                    let length = (try? file.resourceValues(forKeys:[.fileSizeKey]))?.fileSize
                    if length != entry.bytes { state.items[i].bytes = nil }
                }
            }
        }
        try fm.createDirectory(at:location,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try save()
    }

    private func validate(_ e: Entry,index: Int) throws {
        if let length = e.bytes, !(0...128*1024*1024).contains(length) { throw ArchiveError("Invalid stored file length.") }
        let expected = index == 0 ? "index.html" : (e.page ? "p\(index).html" : "r\(index)." + (e.file as NSString).pathExtension)
        guard e.file == expected, index != 0 || (e.page && e.depth == 0),
              e.file.range(of:#"^[a-z0-9]+\.[a-z0-9]{1,6}$"#,options:.regularExpression) != nil,
              e.depth >= 0, e.depth <= options.depth, let u = URL(string:e.url),
              options.allows(u,page:e.page), e.url.count <= 8192 else { throw ArchiveError("Rejected an invalid archive entry.") }
    }
    private func save() throws {
        try JSONEncoder().encode(state).write(to:checkpoint,options:.atomic)
    }
    private func convert(_ text: String, entry: Entry, base: URL, first: Bool) async throws -> Converted {
        let known: [[String:Any]] = state.items.map { ["file":$0.file,"url":$0.url,"page":$0.page] }
        let input: [String:Any] = ["url":base.absoluteString,"kind":entry.page ? "html" : "css",
            "root":options.root.absoluteString,"depth":entry.depth,"first":first,"known":known,
            "depthLimit":options.depth,"pageLimit":options.pages,"cdns":options.cdns,"source":text]
        let value = try await parser.callAsyncJavaScript(script + "\nreturn JSON.stringify(archive(input));",
            arguments:["input":input],in:nil,contentWorld:.defaultClient)
        guard let result = value as? String else { throw ArchiveError("WebKit could not process the document.") }
        return try JSONDecoder().decode(Converted.self,from:Data(result.utf8))
    }
    private func fetch(_ u: URL, page: Bool) async throws -> (Data, URL, String) {
        guard options.allows(u,page:page) else { throw ArchiveError("Out of scope.") }
        let client = sameOrigin(u,options.root) ? site : external
        var request = URLRequest(url:u)
        request.setValue("SiteMirrorPro/3.1 (macOS archiver)",forHTTPHeaderField:"User-Agent")
        let (temp,response) = try await client.download(for:request)
        defer { try? fm.removeItem(at:temp) }
        guard let http = response as? HTTPURLResponse, let final = http.url, sameOrigin(u,final),
              options.allows(final,page:page) else { throw ArchiveError("Unexpected redirect.") }
        guard (200...299).contains(http.statusCode), http.statusCode != 204 else { throw ArchiveError("HTTP \(http.statusCode)") }
        let mime = http.mimeType?.lowercased() ?? ""
        if page != mime.contains("html") { throw ArchiveError("Unexpected content type or expired session.") }
        let text = page || mime.contains("css")
        let size = try temp.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
        guard size > 0, size <= (text ? 12 : 96)*1024*1024 else { throw ArchiveError("Empty or oversized file.") }
        return (try Data(contentsOf:temp,options:.mappedIfSafe),final,mime)
    }
    private func process(_ entry: Entry, index: Int, snapshot: String) async throws -> (Data,[Entry],Int) {
        guard let u = URL(string:entry.url) else { throw ArchiveError("Invalid URL.") }
        let data: Data, base: URL, type: String
        if index == 0 {
            data = Data(snapshot.utf8); base = u; type = "text/html"
        } else {
            (data,base,type) = try await fetch(u,page:entry.page)
        }
        guard entry.page || type.contains("css") || entry.file.hasSuffix(".css") else { return (data,[],0) }
        guard data.count <= 12*1024*1024, let text = String(data:data,encoding:.utf8) else {
            throw ArchiveError("Expected UTF-8 text up to 12 MiB.")
        }
        let output = try await convert(text,entry:entry,base:base,first:index==0)
        guard state.items.count + output.added.count <= 20000 else { throw ArchiveError("Archive item limit.") }
        for (offset,item) in output.added.enumerated() { try validate(item,index:state.items.count+offset) }
        return (Data(output.text.utf8),output.added,output.skipped)
    }

    func run() async throws -> String {
        defer { site.invalidateAndCancel(); external.invalidateAndCancel() }
        let capture = try await browser.callAsyncJavaScript(
            "return {html:document.documentElement.outerHTML,url:location.href,password:!!document.querySelector('input[type=password]')};",
            arguments:[:],in:nil,contentWorld:.defaultClient)
        guard let dict = capture as? [String:Any], let snapshot = dict["html"] as? String,
              let current = dict["url"] as? String, let currentURL = URL(string:current),
              cleanURL(currentURL) == options.root, !snapshot.isEmpty else { throw ArchiveError("Page changed. Wait for loading to finish.") }
        guard dict["password"] as? Bool != true else { throw ArchiveError("Open the page you want after signing in.") }
        let cookies: [HTTPCookie] = await withCheckedContinuation { continuation in
            browser.configuration.websiteDataStore.httpCookieStore.getAllCookies { values in
                continuation.resume(returning: values)
            }
        }
        let storage = site.configuration.httpCookieStorage
        for cookie in cookies {
            let domain = cookie.domain.lowercased().trimmingCharacters(in:CharacterSet(charactersIn:"."))
            let host = options.root.host?.lowercased() ?? ""
            if host == domain || host.hasSuffix("." + domain) { storage?.setCookie(cookie) }
        }
        var i = 0
        while i < state.items.count {
            try Task.checkCancellation()
            let entry = state.items[i]
            if entry.bytes != nil { i += 1; continue }
            if i > 0 { try await Task.sleep(nanoseconds:UInt64(options.delay)*1_000_000) }
            while paused { try await Task.sleep(nanoseconds:120_000_000) }
            try Task.checkCancellation()
            onUpdate?(Double(i)/Double(state.items.count),"Item \(i+1) of \(state.items.count) • \(entry.file)")
            do {
                let (payload,links,skipped) = try await process(entry,index:i,snapshot:snapshot)
                try Task.checkCancellation()
                try payload.write(to:directory.appendingPathComponent(entry.file),options:.atomic)
                state.items.append(contentsOf:links)
                state.items[i].bytes = payload.count
                state.items[i].failed = false
                state.skipped += skipped
                onLog?("Saved \(entry.file)   •   \(payload.count) bytes")
            } catch {
                try Task.checkCancellation()
                state.items[i].failed = true
                let reason = (error as? ArchiveError)?.reason ?? "Transfer, parsing or write error (\((error as NSError).code))"
                onLog?("Failed \(entry.file)   •   \(reason)")
                if i == 0 { try save(); throw ArchiveError(reason) }
                if entry.page {
                    let placeholder = "<!doctype html><meta charset=utf-8><title>Unavailable</title><p>This page was not archived. Resume the archive to retry.</p><a href='index.html'>Back to start</a>"
                    try Data(placeholder.utf8).write(to:directory.appendingPathComponent(entry.file),options:.atomic)
                }
            }
            try save()
            i += 1
        }
        let saved = state.items.filter { $0.bytes != nil }
        let pages = saved.filter { $0.page }.count
        let failures = state.items.filter { $0.bytes == nil }.map { $0.file }
        let size = saved.reduce(Int64(0)) { $0 + Int64($1.bytes ?? 0) }
        let summary = "\(pages) pages • \(saved.count-pages) assets • \(failures.count) failed • \(state.skipped) references skipped"
        let report = "SiteMirror Pro 3.1\n\(summary)\n\(size) bytes saved\nFailed files\n" + failures.joined(separator:"\n")
        try Data(report.utf8).write(to:directory.appendingPathComponent("ARCHIVE-REPORT.txt"),options:.atomic)
        onUpdate?(1,summary)
        return summary
    }
}
