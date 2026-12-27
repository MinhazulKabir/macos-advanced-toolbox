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
        let seed = ["compact33",root.absoluteString, String(pages), String(depth), cdns.sorted().joined(separator:",")].joined(separator:"\n")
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
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        // Handle redirects in the queue so an already saved target is never fetched again.
        completionHandler(nil)
    }
}

private struct Entry: Codable {
    let url: String
    let file: String
    let page: Bool
    let depth: Int
    var bytes: Int? = nil
    var stored: String? = nil
    var alias: Int? = nil
    var digest: String? = nil
    var kind: String? = nil
    var routes: [String]? = nil
    var optionalMap: Bool? = nil
    var failure: String? = nil
    var path: String { stored ?? file }
}
private struct Checkpoint: Codable {
    let id: String
    let layout: Int
    var items: [Entry]
    var skipped = 0
    var repeated = 0
}
private struct Converted: Decodable {
    let text: String
    let added: [Entry]
    let skipped: Int
    let repeated: Int
}
private enum ProbeIssue: Error { case absent }
private struct Transfer {
    let data: Data
    let base: URL
    let mime: String
    let routes: [String]
    var alias: Int? = nil
}

private func sha(_ bytes: Data) -> String {
    var hash = SHA256()
    var start = 0
    while start < bytes.count {
        let end = min(start+1048576,bytes.count)
        hash.update(data:bytes[start..<end])
        start=end
    }
    return hash.finalize().map { String(format:"%02x",$0) }.joined()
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
    private var sent = 0
    private var byURL = [String:Int]()
    private var byHash = [String:Int]()
    private var checkpoint: URL { directory.appendingPathComponent(".sitemirror-31.json") }

    init(options: ArchiveOptions, parent: URL, browser: WKWebView, fresh: Bool) throws {
        self.options = options
        self.browser = browser
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        parser = WKWebView(frame:.zero,configuration:config)
        let hash = options.identity
        let location = parent.appendingPathComponent("SiteMirror-" + hash, isDirectory:true)
        directory = location
        guard let js = Bundle.main.url(forResource:"Archive",withExtension:"js") else { throw ArchiveError("Archive.js is missing.") }
        script = try String(contentsOf:js,encoding:.utf8)
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 45
        cfg.timeoutIntervalForResource = 7200
        cfg.urlCredentialStorage = nil
        cfg.urlCache = nil
        site = URLSession(configuration:cfg,delegate:RedirectGuard(),delegateQueue:nil)
        cfg.httpShouldSetCookies = false
        cfg.httpCookieStorage = nil
        external = URLSession(configuration:cfg,delegate:RedirectGuard(),delegateQueue:nil)
        state = Checkpoint(id:hash,layout:33,items:[Entry(url:options.root.absoluteString,file:"index.html",page:true,depth:0)])
        try checkFolder(location)
        if fm.fileExists(atPath:location.path) {
            guard (try? fm.destinationOfSymbolicLink(atPath:checkpoint.path)) == nil else { throw ArchiveError("Invalid checkpoint link.") }
            let saved = try JSONDecoder().decode(Checkpoint.self,from:Data(contentsOf:checkpoint))
            guard saved.id == hash, saved.layout == 33, saved.items.first?.url == options.root.absoluteString,
                  saved.skipped >= 0, saved.repeated >= 0 else { throw ArchiveError("Unrecognized archive.") }
            if fresh {
                try fm.moveItem(at:location,to:parent.appendingPathComponent("SiteMirror-Previous-" + UUID().uuidString))
            } else {
                state = saved
                for (i,e) in saved.items.enumerated() {
                    try validate(e,i)
                    if let a=e.alias {
                        guard a>=0,a<saved.items.count,a != i,saved.items[a].alias == nil else { throw ArchiveError("Invalid duplicate reference.") }

                        continue
                    }
                    let location = try local(e.path)
                    let actual = (try? location.resourceValues(forKeys:[.fileSizeKey]))?.fileSize
                    if actual != e.bytes { state.items[i].bytes=nil; state.items[i].digest=nil }
                    else if actual != nil { register(i) }
                }
                for (i,e) in saved.items.enumerated() {
                    if let a=e.alias {
                        if state.items[a].bytes == nil { state.items[i].alias=nil; state.items[i].bytes=nil }
                        else {
                            byURL[e.url]=a
                            for route in e.routes ?? [] { byURL[route]=a }
                        }
                    }
                }
            }
        }
        try fm.createDirectory(at:location,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try save()
    }
    private func checkFolder(_ u: URL) throws {
        if (try? fm.destinationOfSymbolicLink(atPath:u.path)) != nil { throw ArchiveError("Linked folders are not allowed.") }
    }
    private func local(_ path:String, create:Bool=false) throws -> URL {
        try checkFolder(directory)
        let u=directory.appendingPathComponent(path)
        let parent=u.deletingLastPathComponent()
        try checkFolder(parent)
        if create && !fm.fileExists(atPath:parent.path) {
            try fm.createDirectory(at:parent,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        }
        try checkFolder(u)
        return u
    }
    private func validate(_ e:Entry,_ i:Int) throws {
        guard safeArchiveName(e.file,index:i,compact:true),safeArchiveName(e.path,index:i,compact:true),
              e.depth>=0,(options.depth<0 || e.depth<=options.depth), (e.bytes ?? 0)>=0,
              let u=URL(string:e.url),options.allows(u,page:e.page),e.url.utf8.count<=8192,
              (e.routes ?? []).allSatisfy({ route in
                  guard let r=URL(string:route) else { return false }
                  return sameOrigin(u,r)
              }) else { throw ArchiveError("Invalid archive entry.") }
    }
    private func register(_ index:Int) {
        let e=state.items[index]
        byURL[e.url]=index
        for key in e.routes ?? [] { byURL[key]=index }
        if let digest=e.digest { byHash[digest]=index }
    }
    private func save() throws {
        try checkFolder(directory)
        try JSONEncoder().encode(state).write(to:checkpoint,options:.atomic)
    }
    private func convert(_ text:String,kind:String,entry:Entry,base:URL,first:Bool) async throws -> Converted {
        for _ in 0..<2 {
            let delta:[[String:Any]] = state.items.dropFirst(sent).map { ["file":$0.file,"url":$0.url,"page":$0.page] }
            let input:[String:Any] = ["url":base.absoluteString,"kind":kind,"current":entry.path,
                "root":options.root.absoluteString,"findSitemap":options.depth<0,"first":first,"depth":entry.depth,"depthLimit":options.depth,
                "pageLimit":options.pages,"known":delta,"offset":sent,"source":text,"cdns":options.cdns]
            let value=try await parser.callAsyncJavaScript(script + "\nreturn JSON.stringify(archive(input));",
                arguments:["input":input],in:nil,contentWorld:.defaultClient)
            guard let result=value as? String else {throw ArchiveError("Conversion failed.")}
            if result == "{\"reload\":true}" { sent=0; continue }
            let output=try JSONDecoder().decode(Converted.self,from:Data(result.utf8))
            sent=state.items.count
            for (j,item) in output.added.enumerated() { try validate(item,state.items.count+j) }
            return output
        }
        throw ArchiveError("WebKit restarted. Resume to retry.")
    }
    private func fetch(_ u:URL, page:Bool, probe:Bool) async throws -> Transfer {
        var next = u
        var visited = [String]()
        for _ in 0..<12 {
            try Task.checkCancellation()
            guard sameOrigin(u,next),options.allows(next,page:page),
                  !visited.contains(next.absoluteString) else { throw ArchiveError("Blocked redirect or loop.") }
            if let known=byURL[next.absoluteString] {
                return Transfer(data:Data(),base:next,mime:"",routes:visited,alias:known)
            }
            visited.append(next.absoluteString)
            let client = sameOrigin(next,options.root) ? site : external
            var request=URLRequest(url:next)
            request.setValue("SiteMirrorPro/3.3 (macOS archiver)",forHTTPHeaderField:"User-Agent")
            let (temp,response)=try await client.download(for:request)
            defer { try? fm.removeItem(at:temp) }
            guard let http=response as? HTTPURLResponse,let final=http.url,sameOrigin(next,final) else { throw ArchiveError("Unexpected response.") }
            if [301,302,303,307,308].contains(http.statusCode) {
                guard let h=http.value(forHTTPHeaderField:"Location"), let resolved=URL(string:h,relativeTo:final)?.absoluteURL,
                      var parts=URLComponents(url:resolved,resolvingAgainstBaseURL:true) else { throw ArchiveError("Missing redirect address.") }
                parts.fragment=nil
                guard let destination=parts.url,
                      (destination.absoluteString.removingPercentEncoding ?? destination.absoluteString).range(of:#"(?i)(logout|signout|delete|unsubscribe|destroy|remove|revoke|checkout)"#,options:.regularExpression)==nil
                else { throw ArchiveError("Unsafe redirect.") }
                next=destination
                try await Task.sleep(nanoseconds:UInt64(options.delay)*1_000_000)
                continue
            }
            if probe && [404,410].contains(http.statusCode) { throw ProbeIssue.absent }
            guard (200...299).contains(http.statusCode), ![204,206].contains(http.statusCode) else { throw ArchiveError("HTTP \(http.statusCode)") }
            let mime=http.mimeType?.lowercased() ?? ""
            if probe && mime.contains("html") { throw ProbeIssue.absent }
            if mime.contains("html") && (!page || !sameOrigin(final,options.root)) { throw ArchiveError("Unexpected HTML or expired session.") }
            return Transfer(data:try Data(contentsOf:temp,options:.mappedIfSafe),base:final,mime:mime,routes:visited)
        }
        throw ArchiveError("Redirect limit.")
    }
    private func process(_ i:Int,snapshot:String) async throws {
        var e=state.items[i]
        guard let url=URL(string:e.url) else { throw ArchiveError("Invalid URL.") }
        let transfer:Transfer
        if i==0 { transfer=Transfer(data:Data(snapshot.utf8),base:url,mime:"text/html",routes:[]) }
        else { transfer=try await fetch(url,page:e.page,probe:e.optionalMap == true) }
        e.failure=nil
        e.routes=transfer.routes
        let mime=transfer.mime
        let ext=(e.file as NSString).pathExtension
        let suffixes=["application/pdf":"pdf","application/zip":"zip","application/json":"json",
            "application/octet-stream":"bin","text/plain":"txt","text/csv":"csv","image/jpeg":"jpg",
            "image/png":"png","image/svg+xml":"svg","image/webp":"webp","image/gif":"gif","image/avif":"avif",
            "font/woff2":"woff2","font/woff":"woff","video/mp4":"mp4","audio/mpeg":"mp3","text/css":"css",
            "application/javascript":"js","text/javascript":"js","application/xml":"xml","text/xml":"xml",
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document":"docx",
            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet":"xlsx"]
        let isHTML=e.page && (mime.contains("html") || mime.isEmpty)
        e.stored=nil
        if !isHTML && (e.page || ext=="bin") {
            let suffix=suffixes[mime] ?? "bin"
            let name=((e.file as NSString).lastPathComponent as NSString).deletingPathExtension
            e.stored="Assets/a"+String(name.dropFirst())+"."+suffix
        }
        let suffix=(e.path as NSString).pathExtension
        let kind:String
        if isHTML { kind="html" }
        else if mime.contains("css") || suffix=="css" { kind="css" }
        else if ["js","mjs","cjs"].contains(suffix) || mime.contains("javascript") { kind="js" }
        else if suffix=="xml" || mime=="text/xml" || mime=="application/xml" { kind="xml" }
        else { kind="binary" }
        e.kind=kind
        try validate(e,i)
        var data=transfer.data
        var converted:Converted?
        if transfer.alias==nil && kind != "binary" {
            if let source=String(data:data,encoding:.utf8) {
                let result=try await convert(source,kind:kind,entry:e,base:transfer.base,first:i==0)
                converted=result
                if kind=="css" || kind=="html" { data=Data(result.text.utf8) }
            } else if kind=="html" || kind=="css" { throw ArchiveError("Text encoding is not UTF-8.") }
        }
        let payload=data
        let digest=await Task.detached(priority:.utility) { sha(payload) }.value
        try Task.checkCancellation()
        let key=(isHTML ? "page-" : "resource-")+digest
        let duplicate=transfer.alias ?? byHash[key]
        if let target=duplicate, target != i {
            e.alias=target; e.bytes=0; e.digest=nil
            byURL[e.url]=target
            for route in transfer.routes { byURL[route]=target }
            onLog?("Reused \(state.items[target].path) for \(e.file)")
        } else {
            let destination=try local(e.path,create:true)
            try await Task.detached(priority:.utility) { try payload.write(to:destination,options:.atomic) }.value
            e.digest=key; e.bytes=payload.count; e.alias=nil
            onLog?("Saved \(e.path) • \(payload.count) bytes")
        }
        state.items[i]=e
        if e.alias == nil { register(i) }
        if let result=converted {
            state.items.append(contentsOf:result.added)
            state.skipped += result.skipped
            state.repeated += result.repeated
        }
    }

    // An extensionless link can resolve to a PDF, and two different URLs can
    // return the same bytes. Resolve every such link after the queue drains.
    private func relink() async throws {
        var aliases=[[String]]()
        for e in state.items where e.bytes != nil {
            let target=e.alias.map { state.items[$0].path } ?? e.path
            if target != e.file { aliases.append([e.file,target]) }
        }
        guard !aliases.isEmpty else { return }
        for i in 0..<state.items.count {
            try Task.checkCancellation()
            while paused {try await Task.sleep(nanoseconds:120_000_000)}
            let e=state.items[i]
            guard e.alias==nil,e.bytes != nil,e.kind=="html" || e.kind=="css" else { continue }
            let file=try local(e.path)
            let source=try String(contentsOf:file,encoding:.utf8)
            let input:[String:Any]=["kind":"relink","root":options.root.absoluteString,"current":e.path,
                "css":e.kind=="css","aliases":aliases,"source":source]
            let result=try await parser.callAsyncJavaScript(script+"\nreturn archive(input);",arguments:["input":input],in:nil,contentWorld:.defaultClient)
            guard let output=result as? String else {throw ArchiveError("Unable to update offline links. Resume to retry.")}
            if output != source {
                let bytes=Data(output.utf8)
                try bytes.write(to:file,options:.atomic)
                state.items[i].bytes=bytes.count
            }
        }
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
        var i=0
        do {
            while i<state.items.count {
                try Task.checkCancellation()
                let entry=state.items[i]
                if entry.bytes != nil { i+=1; continue }
                if i>0 { try await Task.sleep(nanoseconds:UInt64(options.delay)*1_000_000) }
                while paused { try await Task.sleep(nanoseconds:120_000_000) }
                try Task.checkCancellation()
                onUpdate?(Double(i)/Double(state.items.count),"Item \(i+1) of \(state.items.count) • \(entry.file)")
                let before=state.items.count
                do {
                    try await process(i,snapshot:snapshot)
                } catch ProbeIssue.absent {
                    state.items[i].failure="No default sitemap"
                    onLog?("No default sitemap. Following page links.")
                } catch {
                    try Task.checkCancellation()
                    let reason=(error as? ArchiveError)?.reason ?? "Transfer, conversion or write error (\((error as NSError).code))"
                    state.items[i].failure=reason
                    onLog?("Failed \(entry.file) • \(reason)")
                    if i==0 { throw ArchiveError(reason) }
                }
                // Flush discovery before any newly allocated paths are used.
                if before != state.items.count || i%20==0 || state.items[i].stored != nil { try save() }
                i+=1
            }
            try save()
            onUpdate?(0.99,"Updating duplicate links…")
            try await relink()
            try save()
        } catch {
            try save()
            throw error
        }
        let written=state.items.filter { $0.bytes != nil && $0.alias==nil }
        let pages=written.filter { $0.kind=="html" }.count
        let failed=state.items.filter { $0.bytes==nil && $0.failure != "No default sitemap" }
        let duplicates=state.items.filter { $0.alias != nil }.count
        let bytes=written.reduce(Int64(0)) { $0 + Int64($1.bytes ?? 0) }
        let summary="\(pages) pages • \(written.count-pages) files • \(duplicates) duplicates • \(failed.count) failed • \(state.skipped) skipped"
        let header="SiteMirror Pro 3.3\n\(summary)\nRepeated references avoided: \(state.repeated)\nSaved bytes: \(bytes)\n"
        var lines=[header,"Failed entries"]
        for e in failed { lines.append("\(e.file)  \(e.failure ?? "unavailable")") }
        lines.append("\nLocal file map (queries omitted)")
        for e in state.items where e.bytes != nil {
            let path=e.alias.map{state.items[$0].path} ?? e.path
            let remote=e.url.components(separatedBy:"?").first ?? ""
            lines.append("\(path)  \(remote)")
        }
        let report=try local("ARCHIVE-REPORT.txt")
        try Data(lines.joined(separator:"\n").utf8).write(to:report,options:.atomic)
        onUpdate?(1,summary)
        return summary
    }
}
