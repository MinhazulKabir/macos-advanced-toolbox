// Standalone test executable for Install.command --check. Uses temporary files only.
import Foundation

@main
struct DeletionTests {
    static func main() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("SiteMirror-test-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:base,withIntermediateDirectories:false)
        defer { try? fm.removeItem(at:base) }
        let id = "0123456789abcdefabcd"
        let site = base.appendingPathComponent("SiteMirror-"+id,isDirectory:true)
        let previous = base.appendingPathComponent("SiteMirror-Previous-"+UUID().uuidString,isDirectory:true)
        let marker = ".sitemirror-31.json"
        func make(_ url: URL) throws {
            try fm.createDirectory(at:url,withIntermediateDirectories:false)
            let json = """
            {"id":"\(id)","skipped":0,"items":[{"file":"index.html","url":"https://example.org/","depth":0,"page":true},{"file":"r1.css","url":"https://example.org/file.css","depth":0,"page":false}]}
            """
            try Data(json.utf8).write(to:url.appendingPathComponent(marker))
            for name in ["index.html","r1.css","ARCHIVE-REPORT.txt",".DS_Store"] {
                try Data(name.utf8).write(to:url.appendingPathComponent(name))
            }
        }
        func refused(_ selection: [URL]) -> Bool {
            do { _ = try DeletionReview.prepare(selection); return false }
            catch { return true }
        }
        try make(site)
        try make(previous)
        let personal = site.appendingPathComponent("notes.txt")
        let link = site.appendingPathComponent("external")
        let sentinel = base.appendingPathComponent("original.txt")
        try Data("preserve".utf8).write(to:sentinel)
        precondition(refused([base]))
        precondition(refused([site,site]))
        try Data("mine".utf8).write(to:personal)
        precondition(refused([site]))
        try fm.removeItem(at:personal)
        try fm.createSymbolicLink(at:link,withDestinationURL:sentinel)
        precondition(refused([site]))
        try fm.removeItem(at:link)
        let snapshot = try DeletionReview.prepare([site,previous])
        precondition(snapshot.count == 2 && snapshot.first?.count == 5)
        try Data("updated".utf8).write(to:previous.appendingPathComponent("index.html"),options:.atomic)
        precondition(DeletionReview.removeConfirmed(snapshot).isEmpty)
        precondition(fm.fileExists(atPath:site.path))
        let ready = try DeletionReview.prepare([site,previous])
        let done = DeletionReview.removeConfirmed(ready)
        precondition(done.count == 2)
        precondition(!fm.fileExists(atPath:site.path) && !fm.fileExists(atPath:previous.path))
        let untouched = try Data(contentsOf:sentinel)
        precondition(untouched == Data("preserve".utf8))
        print("Archive deletion tests passed using temporary folders.")
    }
}
