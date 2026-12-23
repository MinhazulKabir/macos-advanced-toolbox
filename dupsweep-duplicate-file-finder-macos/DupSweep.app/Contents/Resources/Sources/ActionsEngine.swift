import Foundation
import AppKit
import PDFKit

// MARK: - Safe File Actions, Batch Restore, Folder Merge & Export Engine

enum DSActionMode: String {
    case trash = "trash"
    case move = "move"
    case hardlink = "hardlink"
    case delete = "delete"
}

struct DSActionSummary {
    var batchId: String = ""
    var succeeded: Int = 0
    var failed: Int = 0
    var bytesReclaimed: Int64 = 0
    var errors: [String] = []
}

final class DSActionsEngine {
    static let shared = DSActionsEngine()
    private init() {}

    func executeAction(
        mode: DSActionMode,
        groups: [DuplicateGroup],
        targetFolder: URL? = nil,
        store: DSStore = .shared
    ) -> DSActionSummary {
        let fm = FileManager.default
        let batchId = "B-" + String(UUID().uuidString.prefix(8))
        var summary = DSActionSummary(batchId: batchId)
        var historyBatch: [HistoryRecord] = []

        for group in groups {
            let keeperPath = group.files.first(where: { !$0.selected })?.path
            for file in group.files where file.selected {
                let srcURL = URL(fileURLWithPath: file.path)
                guard fm.fileExists(atPath: srcURL.path) else {
                    summary.failed += 1
                    summary.errors.append("Missing: \(file.name)")
                    continue
                }

                do {
                    switch mode {
                    case .trash:
                        var trashedURL: NSURL?
                        try fm.trashItem(at: srcURL, resultingItemURL: &trashedURL)
                        let dest = (trashedURL as URL?)?.path ?? ""
                        historyBatch.append(HistoryRecord(
                            id: UUID().uuidString,
                            batchId: batchId,
                            timestamp: Date().timeIntervalSince1970,
                            action: "trash",
                            originalPath: file.path,
                            destinationPath: dest,
                            size: file.size,
                            restored: false
                        ))
                        summary.succeeded += 1
                        summary.bytesReclaimed += file.size

                    case .move:
                        guard let dir = targetFolder else {
                            summary.failed += 1
                            continue
                        }
                        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                        let destURL = DSConstants.uniqueDestPath(targetDir: dir, filename: file.name)
                        try fm.moveItem(at: srcURL, to: destURL)
                        historyBatch.append(HistoryRecord(
                            id: UUID().uuidString,
                            batchId: batchId,
                            timestamp: Date().timeIntervalSince1970,
                            action: "move",
                            originalPath: file.path,
                            destinationPath: destURL.path,
                            size: file.size,
                            restored: false
                        ))
                        summary.succeeded += 1
                        summary.bytesReclaimed += file.size

                    case .hardlink:
                        guard let keep = keeperPath, keep != file.path, fm.fileExists(atPath: keep) else {
                            summary.failed += 1
                            summary.errors.append("No keeper for hard link: \(file.name)")
                            continue
                        }
                        let backupURL = srcURL.appendingPathExtension("dupsweep_tmp")
                        try fm.moveItem(at: srcURL, to: backupURL)
                        do {
                            try fm.linkItem(at: URL(fileURLWithPath: keep), to: srcURL)
                            try? fm.removeItem(at: backupURL)
                            historyBatch.append(HistoryRecord(
                                id: UUID().uuidString,
                                batchId: batchId,
                                timestamp: Date().timeIntervalSince1970,
                                action: "hardlink",
                                originalPath: file.path,
                                destinationPath: keep,
                                size: file.size,
                                restored: false
                            ))
                            summary.succeeded += 1
                            summary.bytesReclaimed += file.size
                        } catch {
                            try? fm.moveItem(at: backupURL, to: srcURL)
                            throw error
                        }

                    case .delete:
                        try fm.removeItem(at: srcURL)
                        historyBatch.append(HistoryRecord(
                            id: UUID().uuidString,
                            batchId: batchId,
                            timestamp: Date().timeIntervalSince1970,
                            action: "delete",
                            originalPath: file.path,
                            destinationPath: "",
                            size: file.size,
                            restored: false
                        ))
                        summary.succeeded += 1
                        summary.bytesReclaimed += file.size
                    }
                } catch {
                    summary.failed += 1
                    summary.errors.append("\(file.name): \(error.localizedDescription)")
                }
            }
        }

        store.addHistory(historyBatch)
        return summary
    }

    func trashFolder(path: String, store: DSStore = .shared) -> Result<String, Error> {
        let fm = FileManager.default
        let url = URL(fileURLWithPath: path)
        guard fm.fileExists(atPath: path) else {
            return .failure(NSError(domain: "DupSweep", code: 404, userInfo: [NSLocalizedDescriptionKey: "Folder not found."]))
        }
        do {
            var trashed: NSURL?
            try fm.trashItem(at: url, resultingItemURL: &trashed)
            let dest = (trashed as URL?)?.path ?? ""
            let batchId = "F-" + String(UUID().uuidString.prefix(8))
            store.addHistory([HistoryRecord(
                id: UUID().uuidString,
                batchId: batchId,
                timestamp: Date().timeIntervalSince1970,
                action: "trash",
                originalPath: path,
                destinationPath: dest,
                size: 0,
                restored: false
            )])
            return .success(dest)
        } catch {
            return .failure(error)
        }
    }

    func restoreHistoryRecord(_ rec: HistoryRecord, store: DSStore = .shared) -> Result<String, Error> {
        let fm = FileManager.default
        guard !rec.destinationPath.isEmpty, fm.fileExists(atPath: rec.destinationPath) else {
            return .failure(NSError(domain: "DupSweep", code: 404, userInfo: [NSLocalizedDescriptionKey: "File no longer exists at backup/Trash location."]))
        }
        let origURL = URL(fileURLWithPath: rec.originalPath)
        let parent = origURL.deletingLastPathComponent()
        do {
            try fm.createDirectory(at: parent, withIntermediateDirectories: true)
            let dest = fm.fileExists(atPath: origURL.path)
                ? DSConstants.uniqueDestPath(targetDir: parent, filename: origURL.lastPathComponent)
                : origURL
            try fm.moveItem(at: URL(fileURLWithPath: rec.destinationPath), to: dest)
            store.markRestored(id: rec.id)
            return .success(dest.path)
        } catch {
            return .failure(error)
        }
    }

    func restoreBatch(batchId: String, store: DSStore = .shared) -> (restored: Int, failed: Int) {
        let list = store.listHistory().filter { $0.batchId == batchId && !$0.restored }
        var ok = 0
        var fail = 0
        for rec in list {
            switch restoreHistoryRecord(rec, store: store) {
            case .success: ok += 1
            case .failure: fail += 1
            }
        }
        return (ok, fail)
    }

    func mergeFolders(
        source: String,
        target: String,
        policy: String,
        moveFiles: Bool,
        dryRun: Bool,
        settings: DSSettings,
        store: DSStore = .shared
    ) -> DSMergeSummary {
        return mergeMultipleFolders(
            sources: [source],
            target: target,
            policy: policy,
            moveFiles: moveFiles,
            dryRun: dryRun,
            settings: settings,
            store: store
        )
    }

    func mergeMultipleFolders(
        sources: [String],
        target: String,
        policy: String,
        moveFiles: Bool,
        dryRun: Bool,
        settings: DSSettings,
        store: DSStore = .shared
    ) -> DSMergeSummary {
        let fm = FileManager.default
        let engine = DSScanEngine()
        let normTarget = (target as NSString).expandingTildeInPath
        let targetBase = URL(fileURLWithPath: normTarget, isDirectory: true)
        var summary = DSMergeSummary(dryRun: dryRun)
        var records: [HistoryRecord] = []
        let batchId = "M-" + String(UUID().uuidString.prefix(8))

        if !dryRun {
            try? fm.createDirectory(at: targetBase, withIntermediateDirectories: true)
        }

        // Track existing hashes in target to prevent duplicate copies
        var targetHashes = Set<String>()
        if fm.fileExists(atPath: normTarget) {
            let (existing, _) = engine.walkFiles(roots: [normTarget], settings: settings)
            for e in existing {
                if let h = engine.fullSHA256(path: e.path) { targetHashes.insert(h) }
            }
        }

        for rawSrc in sources {
            let normSrc = (rawSrc as NSString).expandingTildeInPath
            guard fm.fileExists(atPath: normSrc), normSrc != normTarget else { continue }
            let srcPrefix = normSrc.hasSuffix("/") ? normSrc : normSrc + "/"
            let (entries, _) = engine.walkFiles(roots: [normSrc], settings: settings)

            for e in entries {
                let rel = e.path.hasPrefix(srcPrefix) ? String(e.path.dropFirst(srcPrefix.count)) : e.name
                let destURL = targetBase.appendingPathComponent(rel)
                let srcHash = engine.fullSHA256(path: e.path) ?? ""

                if !srcHash.isEmpty && targetHashes.contains(srcHash) && fm.fileExists(atPath: destURL.path) {
                    summary.skipped += 1
                    summary.items.append(DSMergePlanItem(action: "skip", relPath: rel, sourcePath: e.path, destPath: destURL.path, size: e.size, reason: "Identical content already in target"))
                    continue
                }

                var finalDest = destURL
                var actionKind = moveFiles ? "move" : "copy"
                var reason = "New file"

                if fm.fileExists(atPath: destURL.path) {
                    let dstAttr = try? fm.attributesOfItem(atPath: destURL.path)
                    let dstSize = (dstAttr?[.size] as? NSNumber)?.int64Value ?? 0
                    let dstMtime = (dstAttr?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0

                    switch policy {
                    case "skip_existing":
                        summary.skipped += 1
                        summary.items.append(DSMergePlanItem(action: "skip", relPath: rel, sourcePath: e.path, destPath: destURL.path, size: e.size, reason: "Policy: Skip Existing"))
                        continue
                    case "keep_newest":
                        if e.mtime <= dstMtime {
                            summary.skipped += 1
                            summary.items.append(DSMergePlanItem(action: "skip", relPath: rel, sourcePath: e.path, destPath: destURL.path, size: e.size, reason: "Target is newer"))
                            continue
                        }
                        actionKind = "overwrite"
                        reason = "Source is newer"
                    case "keep_largest":
                        if e.size <= dstSize {
                            summary.skipped += 1
                            summary.items.append(DSMergePlanItem(action: "skip", relPath: rel, sourcePath: e.path, destPath: destURL.path, size: e.size, reason: "Target is larger/equal"))
                            continue
                        }
                        actionKind = "overwrite"
                        reason = "Source is larger"
                    case "rename_conflicts":
                        finalDest = DSConstants.uniqueDestPath(targetDir: destURL.deletingLastPathComponent(), filename: destURL.lastPathComponent)
                        actionKind = "rename"
                        reason = "Renamed conflict"
                    default:
                        break
                    }
                }

                if dryRun {
                    if actionKind == "rename" { summary.renamed += 1 }
                    else if moveFiles { summary.moved += 1 }
                    else { summary.copied += 1 }
                    summary.bytesTransferred += e.size
                    summary.items.append(DSMergePlanItem(action: actionKind, relPath: rel, sourcePath: e.path, destPath: finalDest.path, size: e.size, reason: reason))
                    continue
                }

                do {
                    try fm.createDirectory(at: finalDest.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if actionKind == "overwrite" && fm.fileExists(atPath: finalDest.path) {
                        var trashed: NSURL?
                        try? fm.trashItem(at: finalDest, resultingItemURL: &trashed)
                    }
                    if moveFiles {
                        try fm.moveItem(at: URL(fileURLWithPath: e.path), to: finalDest)
                        summary.moved += 1
                    } else {
                        try fm.copyItem(at: URL(fileURLWithPath: e.path), to: finalDest)
                        if actionKind == "rename" { summary.renamed += 1 } else { summary.copied += 1 }
                    }
                    if !srcHash.isEmpty { targetHashes.insert(srcHash) }
                    summary.bytesTransferred += e.size
                    summary.items.append(DSMergePlanItem(action: actionKind, relPath: rel, sourcePath: e.path, destPath: finalDest.path, size: e.size, reason: reason))
                    records.append(HistoryRecord(
                        id: UUID().uuidString,
                        batchId: batchId,
                        timestamp: Date().timeIntervalSince1970,
                        action: moveFiles ? "move" : "merge",
                        originalPath: e.path,
                        destinationPath: finalDest.path,
                        size: e.size,
                        restored: false
                    ))
                } catch {
                    summary.errors.append("\(rel): \(error.localizedDescription)")
                }
            }
        }

        if !dryRun && !records.isEmpty {
            store.addHistory(records)
        }
        return summary
    }

    func mergeUniqueFiles(
        compare: FolderCompareResult,
        dryRun: Bool,
        store: DSStore = .shared
    ) -> (copied: Int, bytes: Int64, errors: [String]) {
        let res = mergeFolders(
            source: compare.folderA,
            target: compare.folderB,
            policy: "skip_existing",
            moveFiles: false,
            dryRun: dryRun,
            settings: store.getSettings(),
            store: store
        )
        return (res.copied + res.renamed, res.bytesTransferred, res.errors)
    }

    func readTextPreview(path: String, maxBytes: Int = 8192) -> String? {
        let ext = (path as NSString).pathExtension.lowercased()
        let textExts: Set<String> = ["txt", "md", "swift", "py", "js", "ts", "json", "xml", "html", "css", "yml", "yaml", "sh", "c", "cpp", "h", "csv", "log", "ini", "toml", "plist", "sql", "rb", "go", "rs", "java"]
        guard textExts.contains(ext) else { return nil }
        guard let fh = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? fh.close() }
        let data = fh.readData(ofLength: maxBytes)
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
    }

    func exportReport(result: ScanResult, format: String, to url: URL) throws {
        if format == "json" {
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try enc.encode(result)
            try data.write(to: url, options: .atomic)
        } else {
            var lines = ["Group,Category,SizeBytes,Size,Selected,Protected,Modified,FileName,FullPath,SHA256"]
            for (idx, g) in result.groups.enumerated() {
                for f in g.files {
                    let escName = f.name.replacingOccurrences(of: "\"", with: "\"\"")
                    let escPath = f.path.replacingOccurrences(of: "\"", with: "\"\"")
                    lines.append("\(idx + 1),\(g.category),\(f.size),\"\(DSConstants.formatSize(f.size))\",\(f.selected),\(f.isProtected),\"\(DSConstants.formatDate(f.mtime))\",\"\(escName)\",\"\(escPath)\",\(g.hash)")
                }
            }
            try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        }
    }
}


// MARK: - Native PDF & DOCX/RTF Document Preview Helper

struct DSDocumentPreview {
    let kind: String               // "pdf", "docx", "text", "none"
    let pageImage: NSImage?
    let pageCount: Int
    let textSnippet: String
    let wordCount: Int
}

extension DSActionsEngine {
    func loadDocumentPreview(path: String) -> DSDocumentPreview {
        let url = URL(fileURLWithPath: path)
        let ext = url.pathExtension.lowercased()

        if ext == "pdf", let doc = PDFDocument(url: url) {
            let count = doc.pageCount
            var thumb: NSImage? = nil
            var text = ""
            if let p0 = doc.page(at: 0) {
                thumb = p0.thumbnail(of: NSSize(width: 520, height: 680), for: .mediaBox)
                text = (p0.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if text.count < 300, count > 1, let p1 = doc.page(at: 1), let s1 = p1.string {
                let extra = s1.trimmingCharacters(in: .whitespacesAndNewlines)
                if !extra.isEmpty {
                    text += (text.isEmpty ? "" : "\n--- Page 2 ---\n") + extra
                }
            }
            let snippet = String(text.prefix(1600))
            let words = text.split { $0.isWhitespace || $0.isNewline }.count
            return DSDocumentPreview(kind: "pdf", pageImage: thumb, pageCount: count, textSnippet: snippet, wordCount: words)
        }

        if ["docx", "doc", "rtf", "rtfd", "odt"].contains(ext) {
            var opts: [NSAttributedString.DocumentReadingOptionKey: Any] = [:]
            if ext == "docx" {
                opts[.documentType] = NSAttributedString.DocumentType.officeOpenXML
            } else if ext == "doc" {
                opts[.documentType] = NSAttributedString.DocumentType.docFormat
            } else if ext == "rtf" {
                opts[.documentType] = NSAttributedString.DocumentType.rtf
            }
            if let attr = try? NSAttributedString(url: url, options: opts, documentAttributes: nil) {
                let raw = attr.string.trimmingCharacters(in: .whitespacesAndNewlines)
                let snippet = String(raw.prefix(2400))
                let words = raw.split { $0.isWhitespace || $0.isNewline }.count
                return DSDocumentPreview(kind: "docx", pageImage: nil, pageCount: 0, textSnippet: snippet, wordCount: words)
            }
        }

        if let txt = readTextPreview(path: path) {
            let words = txt.split { $0.isWhitespace || $0.isNewline }.count
            return DSDocumentPreview(kind: "text", pageImage: nil, pageCount: 0, textSnippet: txt, wordCount: words)
        }

        return DSDocumentPreview(kind: "none", pageImage: nil, pageCount: 0, textSnippet: "", wordCount: 0)
    }
}
