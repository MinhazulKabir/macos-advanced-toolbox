import Foundation

// Read the same checkpoint used by 3.1 and 3.2. Never take a path to remove
// from a web page or from an arbitrary folder selected as a download parent.
func safeArchiveName(_ path:String,index:Int,compact:Bool) -> Bool {
    if index==0 { return path=="index.html" }
    if !compact {
        let ext=(path as NSString).pathExtension
        return path=="p\(index).html" || (path=="r\(index)."+ext && (1...6).contains(ext.utf8.count) &&
            ext.utf8.allSatisfy({ (48...57).contains($0) || (97...122).contains($0) }))
    }
    let prefix=path.hasPrefix("Pages/") ? "Pages/p\(index)-" : "Assets/a\(index)-"
    guard path.hasPrefix(prefix), !path.hasPrefix("Pages/") || path.hasSuffix(".html") else { return false }
    let rest=path.dropFirst(prefix.count).split(separator:".",omittingEmptySubsequences:false)
    guard rest.count==2,(1...36).contains(rest[0].utf8.count),(1...12).contains(rest[1].utf8.count) else {return false}
    func valid(_ c:UInt8)->Bool { (48...57).contains(c) || (97...122).contains(c) }
    return rest[0].utf8.allSatisfy { valid($0) || $0==45 || $0==95 } && rest[1].utf8.allSatisfy { valid($0) }
}

private struct ArchiveRecord: Decodable {
    struct Item: Decodable {
        let url: String
        let depth: Int
        let page: Bool
        let file: String
        let stored: String?
        let alias: Int?
    }
    let layout: Int?
    let id: String
    let items: [Item]
    let skipped: Int
}

struct DeleteIssue: LocalizedError {
    let reason: String
    init(_ reason: String) { self.reason = reason }
    var errorDescription: String? { reason }
}

final class DeletionReview: @unchecked Sendable {
    let folder: URL
    let host: String
    let count: Int
    let bytes: Int64
    private let handle: UnsafeMutableRawPointer
    deinit { sm_end(handle) }

    // Each handle is used sequentially, first by review, then by the worker
    // after the user confirms this exact list. It is never exposed to WebKit.
    init(_ folder: URL) throws {
        let name = folder.lastPathComponent
        let parent = folder.deletingLastPathComponent().resolvingSymlinksInPath()
        let invalid = DeleteIssue("Select an original SiteMirror 3.1, 3.2 or 3.3 archive folder with a valid checkpoint.\n\n" + folder.path)
        guard folder.isFileURL, name.hasPrefix("SiteMirror-"),
              let token = sm_begin(parent.path, name) else { throw invalid }
        var owned = false
        defer { if !owned { sm_end(token) } }
        guard let raw = sm_manifest(token) else { throw invalid }
        let data = Data(bytes:raw, count:sm_manifest_size(token))
        guard let record = try? JSONDecoder().decode(ArchiveRecord.self,from:data),
              record.id.utf8.count == 20, record.id.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              !record.items.isEmpty, record.skipped >= 0,
              let first = record.items.first, first.page, first.depth == 0,
              let root = URL(string:first.url), ["https","http"].contains(root.scheme ?? ""),
              let site = root.host, !site.isEmpty else { throw invalid }
        let oldPrefix = "SiteMirror-Previous-"
        let isPrevious = name.hasPrefix(oldPrefix) && UUID(uuidString:String(name.dropFirst(oldPrefix.count))) != nil
        guard name == "SiteMirror-" + record.id || isPrevious else { throw invalid }

        let compact = record.layout==33
        guard record.layout==nil || compact else { throw invalid }
        if compact && sm_compact(token) != 1 { throw invalid }
        for (i,item) in record.items.enumerated() {
            let path=item.stored ?? item.file
            guard safeArchiveName(item.file,index:i,compact:compact),
                  safeArchiveName(path,index:i,compact:compact),item.depth>=0 else { throw invalid }
            if let alias=item.alias {
                guard compact, alias>=0, alias<record.items.count, alias != i, record.items[alias].alias==nil else { throw invalid }
            } else if sm_allow(token,path) != 1 { throw invalid }
        }
        guard sm_review(token) == 1 else {
            throw DeleteIssue("Cannot verify every file. Move any unrelated files, folders or links out of the archive and check permissions.\n\n" + folder.path)
        }
        self.folder = parent.appendingPathComponent(name,isDirectory:true)
        host = site
        count = sm_count(token)
        bytes = sm_bytes(token)
        handle = token
        owned = true
    }

    static func prepare(_ urls: [URL]) throws -> [DeletionReview] {
        guard !urls.isEmpty, urls.count <= 32 else { throw DeleteIssue("Choose 1 to 32 archives at a time.") }
        let list = try urls.map { try DeletionReview($0) }
        guard Set(list.map { $0.folder.path }).count == list.count else { throw DeleteIssue("Choose each folder only once.") }
        return list
    }

    static func removeConfirmed(_ list: [DeletionReview]) -> [URL] {
        guard list.allSatisfy({ sm_unchanged($0.handle) == 1 }) else { return [] }
        var deleted = [URL]()
        for item in list {
            guard sm_delete_confirmed(item.handle) == 1 else { break }
            deleted.append(item.folder)
        }
        return deleted
    }
}
