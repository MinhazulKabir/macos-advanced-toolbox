import Foundation
import CryptoKit
import Darwin

// MARK: - High-Speed Native Swift + POSIX + CryptoKit Duplicate Engine

final class DSScanEngine {
    private let cancelLock = NSLock()
    private var _cancelled = false
    var lastPhotoScannedCount: Int = 0

    func resetCancel() {
        cancelLock.lock()
        _cancelled = false
        cancelLock.unlock()
    }

    func cancel() {
        cancelLock.lock()
        _cancelled = true
        cancelLock.unlock()
    }

    var isCancelled: Bool {
        cancelLock.lock(); defer { cancelLock.unlock() }
        return _cancelled
    }

    // Fast hex conversion using static lookup table (zero String(format:) overhead)
    private static let hexDigits: [UInt8] = Array("0123456789abcdef".utf8)
    @inline(__always)
    static func digestToHex(_ digest: SHA256.Digest) -> String {
        var out = [UInt8](repeating: 0, count: 64)
        var i = 0
        for byte in digest {
            out[i] = hexDigits[Int(byte >> 4)]
            out[i + 1] = hexDigits[Int(byte & 0x0F)]
            i += 2
        }
        return String(decoding: out, as: UTF8.self)
    }

    // MARK: - Helper: Protected Path Check

    static func isProtectedPath(_ path: String, protectedDirs: [String]) -> Bool {
        guard !protectedDirs.isEmpty else { return false }
        for dir in protectedDirs where !dir.isEmpty {
            let pDir = (dir as NSString).expandingTildeInPath
            if path == pDir || path.hasPrefix(pDir + "/") {
                return true
            }
        }
        return false
    }

    // MARK: - Helper: Parallel High-Speed File Walker

    struct ScannedEntry {
        let path: String
        let name: String
        let dirPath: String
        let size: Int64
        let mtime: TimeInterval
        let category: String
    }

    private func walkSingleDirectory(
        rootURL: URL,
        settings: DSSettings,
        excludeDirSet: Set<String>,
        excludeExtSet: Set<String>,
        allowedExtensions: Set<String>?,
        keySet: Set<URLResourceKey>,
        keys: [URLResourceKey],
        opts: FileManager.DirectoryEnumerationOptions,
        onCountBump: ((Int, String) -> Void)?
    ) -> (entries: [ScannedEntry], totalBytes: Int64) {
        let fm = FileManager.default
        var results: [ScannedEntry] = []
        results.reserveCapacity(1024)
        var totalBytes: Int64 = 0
        let minSize = settings.minSizeBytes
        let maxSize = settings.maxSizeBytes
        let followSym = settings.followSymlinks
        let checkExcludeExt = !excludeExtSet.isEmpty

        guard let enumerator = fm.enumerator(at: rootURL, includingPropertiesForKeys: keys, options: opts) else {
            return ([], 0)
        }

        while let obj = enumerator.nextObject() {
            if isCancelled { break }
            guard let url = obj as? URL else { continue }
            let name = url.lastPathComponent
            if DSConstants.defaultExcludeFiles.contains(name) { continue }

            guard let rv = try? url.resourceValues(forKeys: keySet) else { continue }
            if !followSym && rv.isSymbolicLink == true {
                if rv.isDirectory == true { enumerator.skipDescendants() }
                continue
            }
            if rv.isDirectory == true {
                if excludeDirSet.contains(name.lowercased()) {
                    enumerator.skipDescendants()
                }
                continue
            }
            guard rv.isRegularFile == true else { continue }

            let size = Int64(rv.fileSize ?? 0)
            if size < minSize { continue }
            if maxSize > 0 && size > maxSize { continue }

            if checkExcludeExt || allowedExtensions != nil {
                let ext = url.pathExtension.lowercased()
                if checkExcludeExt && excludeExtSet.contains(ext) { continue }
                if let allowed = allowedExtensions, !allowed.contains(ext) { continue }
            }

            let path = url.path
            let mtime = rv.contentModificationDate?.timeIntervalSince1970 ?? 0
            let dirPath = (path as NSString).deletingLastPathComponent
            results.append(ScannedEntry(
                path: path,
                name: name,
                dirPath: dirPath,
                size: size,
                mtime: mtime,
                category: "" // Deferred until duplicate candidates are confirmed!
            ))
            totalBytes += size

            if results.count & 511 == 0 {
                onCountBump?(512, path)
            }
        }
        let rem = results.count & 511
        if rem > 0 { onCountBump?(rem, "") }
        return (results, totalBytes)
    }

    func walkFiles(
        roots: [String],
        settings: DSSettings,
        allowedExtensions: Set<String>? = nil,
        onProgress: ((ScanProgress) -> Void)? = nil
    ) -> (entries: [ScannedEntry], totalBytes: Int64) {
        let fm = FileManager.default
        let excludeDirSet = Set(settings.excludeDirs.map { $0.lowercased() })
        let excludeExtSet = Set(settings.excludeExtensions.map { $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) })

        var opts: FileManager.DirectoryEnumerationOptions = []
        if !settings.includeHidden { opts.insert(.skipsHiddenFiles) }
        if !settings.scanPackages { opts.insert(.skipsPackageDescendants) }

        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        let keySet = Set(keys)

        // Expand top-level subdirectories across all roots so we can walk in parallel!
        var topFiles: [ScannedEntry] = []
        var topBytes: Int64 = 0
        var subDirsToWalk: [URL] = []
        var seenRoots = Set<String>()

        for rawRoot in roots {
            if isCancelled { break }
            let rootURL = URL(fileURLWithPath: (rawRoot as NSString).expandingTildeInPath).standardizedFileURL
            guard seenRoots.insert(rootURL.path).inserted else { continue }
            guard let children = try? fm.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: keys, options: opts) else {
                subDirsToWalk.append(rootURL)
                continue
            }
            for child in children {
                let name = child.lastPathComponent
                if DSConstants.defaultExcludeFiles.contains(name) { continue }
                guard let rv = try? child.resourceValues(forKeys: keySet) else { continue }
                if !settings.followSymlinks && rv.isSymbolicLink == true { continue }
                if rv.isDirectory == true {
                    if !excludeDirSet.contains(name.lowercased()) {
                        subDirsToWalk.append(child)
                    }
                } else if rv.isRegularFile == true {
                    let size = Int64(rv.fileSize ?? 0)
                    if size < settings.minSizeBytes { continue }
                    if settings.maxSizeBytes > 0 && size > settings.maxSizeBytes { continue }
                    let ext = child.pathExtension.lowercased()
                    if !excludeExtSet.isEmpty && excludeExtSet.contains(ext) { continue }
                    if let allowed = allowedExtensions, !allowed.contains(ext) { continue }
                    let path = child.path
                    topFiles.append(ScannedEntry(
                        path: path,
                        name: name,
                        dirPath: rootURL.path,
                        size: size,
                        mtime: rv.contentModificationDate?.timeIntervalSince1970 ?? 0,
                        category: ""
                    ))
                    topBytes += size
                }
            }
        }

        if subDirsToWalk.isEmpty {
            return (topFiles, topBytes)
        }

        // Parallel walk across top-level subdirectories with 100ms throttled progress
        let workerCount = max(2, min(settings.workers, min(8, subDirsToWalk.count)))
        let progLock = NSLock()
        var runningCount = topFiles.count
        var lastReportTime = CFAbsoluteTimeGetCurrent()

        let bucketLock = NSLock()
        var buckets = [[ScannedEntry]](repeating: [], count: workerCount)
        var bucketBytes = [Int64](repeating: 0, count: workerCount)

        DispatchQueue.concurrentPerform(iterations: workerCount) { wIdx in
            var localEntries: [ScannedEntry] = []
            var localBytes: Int64 = 0
            var idx = wIdx
            while idx < subDirsToWalk.count {
                if self.isCancelled { break }
                let (ents, b) = self.walkSingleDirectory(
                    rootURL: subDirsToWalk[idx],
                    settings: settings,
                    excludeDirSet: excludeDirSet,
                    excludeExtSet: excludeExtSet,
                    allowedExtensions: allowedExtensions,
                    keySet: keySet,
                    keys: keys,
                    opts: opts
                ) { delta, samplePath in
                    progLock.lock()
                    runningCount += delta
                    let now = CFAbsoluteTimeGetCurrent()
                    let shouldEmit = (now - lastReportTime) >= 0.10
                    let c = runningCount
                    if shouldEmit { lastReportTime = now }
                    progLock.unlock()
                    if shouldEmit {
                        onProgress?(ScanProgress(phase: "Scanning files…", scannedFiles: c, candidateFiles: 0, progress: 0.25, currentPath: samplePath))
                    }
                }
                localEntries.append(contentsOf: ents)
                localBytes += b
                idx += workerCount
            }
            bucketLock.lock()
            buckets[wIdx] = localEntries
            bucketBytes[wIdx] = localBytes
            bucketLock.unlock()
        }

        var totalCount = topFiles.count
        var totalBytes = topBytes
        for i in 0..<workerCount {
            totalCount += buckets[i].count
            totalBytes += bucketBytes[i]
        }

        var merged: [ScannedEntry] = []
        merged.reserveCapacity(totalCount)
        merged.append(contentsOf: topFiles)
        for i in 0..<workerCount {
            merged.append(contentsOf: buckets[i])
        }
        return (merged, totalBytes)
    }

    // MARK: - Zero-Allocation POSIX + CryptoKit SHA-256 Hashers

    private func partialSHA256Digest(path: String, size: Int64, buf: inout [UInt8]) -> SHA256.Digest? {
        let fd = Darwin.open(path, O_RDONLY)
        guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }

        var hasher = SHA256()
        let chunk = DSConstants.partialHashBytes // 8 KB

        if size <= Int64(chunk * 3) {
            var offset: off_t = 0
            while offset < off_t(size) {
                let n = buf.withUnsafeMutableBytes { ptr -> ssize_t in
                    Darwin.pread(fd, ptr.baseAddress, min(ptr.count, Int(size) - Int(offset)), offset)
                }
                if n <= 0 { break }
                buf.withUnsafeBytes { ptr in
                    hasher.update(bufferPointer: UnsafeRawBufferPointer(start: ptr.baseAddress, count: n))
                }
                offset += off_t(n)
            }
        } else {
            let offsets: [off_t] = [
                0,
                off_t(max(0, (size / 2) - Int64(chunk / 2))),
                off_t(max(0, size - Int64(chunk)))
            ]
            for off in offsets {
                let n = buf.withUnsafeMutableBytes { ptr -> ssize_t in
                    Darwin.pread(fd, ptr.baseAddress, chunk, off)
                }
                if n > 0 {
                    buf.withUnsafeBytes { ptr in
                        hasher.update(bufferPointer: UnsafeRawBufferPointer(start: ptr.baseAddress, count: n))
                    }
                }
            }
        }
        return hasher.finalize()
    }

    private func partialSHA256(path: String, size: Int64) -> String? {
        var buf = [UInt8](repeating: 0, count: DSConstants.partialHashBytes)
        guard let d = partialSHA256Digest(path: path, size: size, buf: &buf) else { return nil }
        return Self.digestToHex(d)
    }

    private func fullSHA256Digest(path: String, buf: inout [UInt8]) -> SHA256.Digest? {
        let fd = Darwin.open(path, O_RDONLY)
        guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }

        var hasher = SHA256()
        while !isCancelled {
            let n = buf.withUnsafeMutableBytes { ptr -> ssize_t in
                Darwin.read(fd, ptr.baseAddress, ptr.count)
            }
            if n < 0 { return nil }
            if n == 0 { break }
            buf.withUnsafeBytes { ptr in
                hasher.update(bufferPointer: UnsafeRawBufferPointer(start: ptr.baseAddress, count: n))
            }
        }
        if isCancelled { return nil }
        return hasher.finalize()
    }

    func fullSHA256(path: String) -> String? {
        var buf = [UInt8](repeating: 0, count: 1_048_576) // 1 MB sequential buffer
        guard let d = fullSHA256Digest(path: path, buf: &buf) else { return nil }
        return Self.digestToHex(d)
    }

    // MARK: - 1. Exact Duplicate Files Scan (Ultra-Fast 3-Stage Zero-Contention Pipeline)

    private struct SizeDigestKey: Hashable {
        let size: Int64
        let digest: SHA256.Digest
    }

    func scanDuplicates(
        roots: [String],
        settings: DSSettings,
        onProgress: @escaping (ScanProgress) -> Void
    ) -> ScanResult {
        resetCancel()
        let t0 = Date().timeIntervalSince1970

        onProgress(ScanProgress(phase: "Discovering files…", scannedFiles: 0, candidateFiles: 0, progress: 0.05, currentPath: roots.first ?? ""))
        let walked = walkFiles(roots: roots, settings: settings, onProgress: onProgress)
        if isCancelled {
            return ScanResult(id: UUID().uuidString, timestamp: Date().timeIntervalSince1970, roots: roots, totalFilesScanned: walked.entries.count, totalBytesScanned: walked.totalBytes, durationSec: Date().timeIntervalSince1970 - t0, groups: [])
        }

        // Stage 1: Group by exact file size (instant O(N))
        var bySize: [Int64: [ScannedEntry]] = [:]
        bySize.reserveCapacity(walked.entries.count / 2)
        for e in walked.entries {
            bySize[e.size, default: []].append(e)
        }
        var sizeCandidates: [ScannedEntry] = []
        for (_, arr) in bySize where arr.count > 1 {
            sizeCandidates.append(contentsOf: arr)
        }
        bySize.removeAll(keepingCapacity: false)

        if sizeCandidates.isEmpty {
            onProgress(ScanProgress(phase: "Completed", scannedFiles: walked.entries.count, candidateFiles: 0, progress: 1.0, currentPath: ""))
            return ScanResult(id: UUID().uuidString, timestamp: Date().timeIntervalSince1970, roots: roots, totalFilesScanned: walked.entries.count, totalBytesScanned: walked.totalBytes, durationSec: Date().timeIntervalSince1970 - t0, groups: [])
        }

        onProgress(ScanProgress(phase: "Fast partial hashing \(sizeCandidates.count) candidates…", scannedFiles: walked.entries.count, candidateFiles: sizeCandidates.count, progress: 0.35, currentPath: ""))

        // Stage 2: Partial SHA-256 (bounded worker pool, thread-local dicts -> ZERO lock contention!)
        let workers = max(2, min(settings.workers, min(ProcessInfo.processInfo.activeProcessorCount, sizeCandidates.count)))
        let progLock = NSLock()
        var partDone = 0
        var lastReport = CFAbsoluteTimeGetCurrent()

        var partialBuckets = [[SizeDigestKey: [ScannedEntry]]](repeating: [:], count: workers)
        let bucketMergeLock = NSLock()

        DispatchQueue.concurrentPerform(iterations: workers) { wIdx in
            var localMap: [SizeDigestKey: [ScannedEntry]] = [:]
            var buf = [UInt8](repeating: 0, count: DSConstants.partialHashBytes)
            var idx = wIdx
            var localDone = 0
            while idx < sizeCandidates.count {
                if self.isCancelled { break }
                let entry = sizeCandidates[idx]
                if let digest = self.partialSHA256Digest(path: entry.path, size: entry.size, buf: &buf) {
                    localMap[SizeDigestKey(size: entry.size, digest: digest), default: []].append(entry)
                }
                localDone += 1
                if localDone & 63 == 0 {
                    progLock.lock()
                    partDone += 64
                    let now = CFAbsoluteTimeGetCurrent()
                    let emit = (now - lastReport) >= 0.10
                    let d = partDone
                    if emit { lastReport = now }
                    progLock.unlock()
                    if emit {
                        let frac = 0.35 + 0.30 * (Double(d) / Double(max(1, sizeCandidates.count)))
                        onProgress(ScanProgress(phase: "Partial hashing (\(d)/\(sizeCandidates.count))…", scannedFiles: walked.entries.count, candidateFiles: sizeCandidates.count, progress: frac, currentPath: entry.name))
                    }
                }
                idx += workers
            }
            bucketMergeLock.lock()
            partialBuckets[wIdx] = localMap
            bucketMergeLock.unlock()
        }

        if isCancelled {
            return ScanResult(id: UUID().uuidString, timestamp: Date().timeIntervalSince1970, roots: roots, totalFilesScanned: walked.entries.count, totalBytesScanned: walked.totalBytes, durationSec: Date().timeIntervalSince1970 - t0, groups: [])
        }

        // Merge partial buckets
        var byPartial: [SizeDigestKey: [ScannedEntry]] = [:]
        for b in partialBuckets {
            for (k, v) in b { byPartial[k, default: []].append(contentsOf: v) }
        }
        partialBuckets.removeAll()

        // Short-circuit: files <= 24 KB are ALREADY 100% full-hashed in Stage 2! Skip Stage 3 for them!
        let smallLimit = Int64(DSConstants.partialHashBytes * 3)
        var byFull: [SHA256.Digest: [ScannedEntry]] = [:]
        var fullCandidates: [ScannedEntry] = []

        for (k, arr) in byPartial where arr.count > 1 {
            if k.size <= smallLimit {
                byFull[k.digest, default: []].append(contentsOf: arr)
            } else {
                fullCandidates.append(contentsOf: arr)
            }
        }
        byPartial.removeAll()

        // Stage 3: Full SHA-256 only for files > 24 KB with matching partial hashes
        if !fullCandidates.isEmpty {
            let fWorkers = max(2, min(settings.workers, min(ProcessInfo.processInfo.activeProcessorCount, fullCandidates.count)))
            var fullDone = 0
            lastReport = CFAbsoluteTimeGetCurrent()
            var fullBuckets = [[SHA256.Digest: [ScannedEntry]]](repeating: [:], count: fWorkers)

            DispatchQueue.concurrentPerform(iterations: fWorkers) { wIdx in
                var localMap: [SHA256.Digest: [ScannedEntry]] = [:]
                var buf = [UInt8](repeating: 0, count: 1_048_576) // 1 MB reusable buffer per worker
                var idx = wIdx
                var localDone = 0
                while idx < fullCandidates.count {
                    if self.isCancelled { break }
                    let entry = fullCandidates[idx]
                    if let digest = self.fullSHA256Digest(path: entry.path, buf: &buf) {
                        localMap[digest, default: []].append(entry)
                    }
                    localDone += 1
                    if localDone & 7 == 0 {
                        progLock.lock()
                        fullDone += 8
                        let now = CFAbsoluteTimeGetCurrent()
                        let emit = (now - lastReport) >= 0.10
                        let d = fullDone
                        if emit { lastReport = now }
                        progLock.unlock()
                        if emit {
                            let frac = 0.65 + 0.30 * (Double(d) / Double(max(1, fullCandidates.count)))
                            onProgress(ScanProgress(phase: "Verifying SHA-256 (\(d)/\(fullCandidates.count))…", scannedFiles: walked.entries.count, candidateFiles: fullCandidates.count, progress: frac, currentPath: entry.name))
                        }
                    }
                    idx += fWorkers
                }
                bucketMergeLock.lock()
                fullBuckets[wIdx] = localMap
                bucketMergeLock.unlock()
            }

            for b in fullBuckets {
                for (k, v) in b { byFull[k, default: []].append(contentsOf: v) }
            }
        }

        // Build final duplicate groups (only now compute hex hash + category!)
        var groups: [DuplicateGroup] = []
        groups.reserveCapacity(byFull.count)
        for (digest, entries) in byFull where entries.count > 1 {
            let hexHash = Self.digestToHex(digest)
            let sortedEntries = entries.sorted { $0.mtime > $1.mtime }
            let cat = DSConstants.detectCategory(path: sortedEntries[0].path)
            let items = sortedEntries.map { e in
                DuplicateFileItem(
                    path: e.path,
                    name: e.name,
                    dirPath: e.dirPath,
                    size: e.size,
                    mtime: e.mtime,
                    category: cat,
                    selected: false,
                    isProtected: Self.isProtectedPath(e.path, protectedDirs: settings.protectedDirs),
                    similarity: 100
                )
            }
            groups.append(DuplicateGroup(
                id: String(hexHash.prefix(12)),
                hash: hexHash,
                size: sortedEntries[0].size,
                category: cat,
                files: items
            ))
        }
        groups.sort { $0.reclaimableBytes > $1.reclaimableBytes }

        Self.applyAutoSelect(groups: &groups, rule: settings.defaultAutoSelectRule, allowRemoveAll: settings.allowRemoveAllCopies)
        onProgress(ScanProgress(phase: "Completed", scannedFiles: walked.entries.count, candidateFiles: fullCandidates.count, progress: 1.0, currentPath: ""))

        return ScanResult(
            id: UUID().uuidString,
            timestamp: Date().timeIntervalSince1970,
            roots: roots,
            totalFilesScanned: walked.entries.count,
            totalBytesScanned: walked.totalBytes,
            durationSec: Date().timeIntervalSince1970 - t0,
            groups: groups
        )
    }

    // MARK: - 2. Auto-Select Rules Engine

    static func applyAutoSelect(groups: inout [DuplicateGroup], rule: String, allowRemoveAll: Bool) {
        for gIdx in groups.indices {
            if rule == "deselect_all" {
                for fIdx in groups[gIdx].files.indices { groups[gIdx].files[fIdx].selected = false }
                continue
            }
            let files = groups[gIdx].files
            guard files.count > 1 else { continue }

            var keepIdx = 0
            switch rule {
            case "keep_newest":
                keepIdx = files.indices.max(by: { files[$0].mtime < files[$1].mtime }) ?? 0
            case "keep_oldest":
                keepIdx = files.indices.min(by: { files[$0].mtime < files[$1].mtime }) ?? 0
            case "keep_shortest_name":
                keepIdx = files.indices.min(by: { files[$0].name.count < files[$1].name.count }) ?? 0
            case "keep_longest_name":
                keepIdx = files.indices.max(by: { files[$0].name.count < files[$1].name.count }) ?? 0
            case "keep_shortest_path":
                keepIdx = files.indices.min(by: { files[$0].path.count < files[$1].path.count }) ?? 0
            case "keep_largest":
                keepIdx = files.indices.max(by: { files[$0].size < files[$1].size }) ?? 0
            default:
                keepIdx = 0
            }

            for fIdx in groups[gIdx].files.indices {
                if groups[gIdx].files[fIdx].isProtected {
                    groups[gIdx].files[fIdx].selected = false
                } else {
                    groups[gIdx].files[fIdx].selected = (fIdx != keepIdx)
                }
            }

            if !allowRemoveAll && groups[gIdx].files.allSatisfy({ $0.selected }) {
                groups[gIdx].files[keepIdx].selected = false
            }
        }
    }

    // MARK: - 3. Similar Photos Scanner (Pure Apple ImageIO 64-bit dHash, Throttled Concurrent)

    func scanSimilarPhotos(
        roots: [String],
        settings: DSSettings,
        threshold: Int,
        onProgress: @escaping (ScanProgress) -> Void
    ) -> [DuplicateGroup] {
        resetCancel()
        let fm = FileManager.default

        // Resolve .photoslibrary if explicitly passed, without blocking on huge iCloud libraries by surprise
        var expandedRoots: [String] = []
        var seenRoot = Set<String>()
        func addRoot(_ p: String) {
            let std = URL(fileURLWithPath: (p as NSString).expandingTildeInPath).standardizedFileURL.path
            if seenRoot.insert(std).inserted { expandedRoots.append(std) }
        }
        for r in roots {
            let exp = (r as NSString).expandingTildeInPath
            if exp.lowercased().hasSuffix(".photoslibrary") {
                let orig = (exp as NSString).appendingPathComponent("originals")
                let mast = (exp as NSString).appendingPathComponent("Masters")
                if fm.fileExists(atPath: orig) { addRoot(orig) }
                else if fm.fileExists(atPath: mast) { addRoot(mast) }
                else { addRoot(exp) }
            } else {
                addRoot(exp)
            }
        }

        onProgress(ScanProgress(phase: "Finding photos…", scannedFiles: 0, candidateFiles: 0, progress: 0.05, currentPath: ""))
        let walked = walkFiles(roots: expandedRoots, settings: settings, allowedExtensions: DSConstants.imageExtensions, onProgress: onProgress)
        let entries = walked.entries
        lastPhotoScannedCount = entries.count
        guard entries.count > 1 else {
            onProgress(ScanProgress(phase: "Completed", scannedFiles: entries.count, candidateFiles: entries.count, progress: 1.0, currentPath: ""))
            return []
        }

        // Cap workers to half CPU cores (max 4) so macOS WindowServer & UI NEVER hang during ImageIO decoding
        let cpuCount = ProcessInfo.processInfo.activeProcessorCount
        let workers = max(2, min(4, max(2, cpuCount / 2)))
        let progLock = NSLock()
        var done = 0
        var lastReport = CFAbsoluteTimeGetCurrent()
        var buckets = [[(entry: ScannedEntry, dhash: UInt64, ahash: UInt64, dims: String)]](repeating: [], count: workers)
        let mergeLock = NSLock()

        DispatchQueue.concurrentPerform(iterations: workers) { wIdx in
            var local: [(entry: ScannedEntry, dhash: UInt64, ahash: UInt64, dims: String)] = []
            local.reserveCapacity(entries.count / workers + 1)
            var idx = wIdx
            while idx < entries.count {
                if self.isCancelled { break }
                let e = entries[idx]
                autoreleasepool {
                    let url = URL(fileURLWithPath: e.path)
                    if let fp = DSImageIO.shared.computeFastPhotoFingerprint(url: url) {
                        local.append((e, fp.dhash, fp.ahash, fp.dims))
                    }
                }
                progLock.lock()
                done += 1
                let now = CFAbsoluteTimeGetCurrent()
                let emit = (now - lastReport) >= 0.12
                let d = done
                if emit { lastReport = now }
                progLock.unlock()
                if emit {
                    onProgress(ScanProgress(
                        phase: "Analyzing photos (\(d)/\(entries.count))…",
                        scannedFiles: entries.count,
                        candidateFiles: d,
                        progress: 0.12 + 0.78 * Double(d) / Double(entries.count),
                        currentPath: e.name
                    ))
                }
                idx += workers
            }
            mergeLock.lock()
            buckets[wIdx] = local
            mergeLock.unlock()
        }
        if isCancelled { return [] }

        let hashed = buckets.flatMap { $0 }
        guard hashed.count > 1 else {
            onProgress(ScanProgress(phase: "Completed", scannedFiles: entries.count, candidateFiles: hashed.count, progress: 1.0, currentPath: ""))
            return []
        }

        onProgress(ScanProgress(phase: "Grouping \(hashed.count) photos…", scannedFiles: entries.count, candidateFiles: hashed.count, progress: 0.92, currentPath: ""))

        // Fast 2-Stage Clustering using combined dHash + aHash similarity
        struct HashPair: Hashable { let d: UInt64; let a: UInt64 }
        var exactMap: [HashPair: [Int]] = [:]
        exactMap.reserveCapacity(hashed.count)
        for (i, item) in hashed.enumerated() {
            exactMap[HashPair(d: item.dhash, a: item.ahash), default: []].append(i)
        }
        let uniqueKeys = Array(exactMap.keys)
        let uCount = uniqueKeys.count
        var visitedKey = [Bool](repeating: false, count: uCount)
        var groups: [DuplicateGroup] = []

        for i in 0..<uCount {
            if isCancelled { break }
            if visitedKey[i] { continue }
            let ki = uniqueKeys[i]
            var cluster: [(Int, Int)] = []
            if let baseIndices = exactMap[ki] {
                for bIdx in baseIndices { cluster.append((bIdx, 100)) }
            }
            for j in (i + 1)..<uCount where !visitedKey[j] {
                let kj = uniqueKeys[j]
                let sim = DSImageIO.combinedPhotoSimilarity(dA: ki.d, aA: ki.a, dB: kj.d, aB: kj.a)
                if sim >= threshold {
                    visitedKey[j] = true
                    if let matchIndices = exactMap[kj] {
                        for mIdx in matchIndices { cluster.append((mIdx, sim)) }
                    }
                }
            }
            if cluster.count > 1 {
                visitedKey[i] = true
                let items = cluster.map { (idx, sim) -> DuplicateFileItem in
                    let h = hashed[idx]
                    return DuplicateFileItem(
                        path: h.entry.path,
                        name: h.entry.name,
                        dirPath: h.entry.dirPath,
                        size: h.entry.size,
                        mtime: h.entry.mtime,
                        category: "Images",
                        selected: false,
                        isProtected: Self.isProtectedPath(h.entry.path, protectedDirs: settings.protectedDirs),
                        similarity: sim,
                        dimensions: h.dims
                    )
                }.sorted { $0.size > $1.size }

                groups.append(DuplicateGroup(
                    id: String(format: "%016llx", ki.d),
                    hash: "pHash \(String(format: "%016llx", ki.d))",
                    size: items.first?.size ?? 0,
                    category: "Images",
                    files: items
                ))
            }
        }

        groups.sort { $0.reclaimableBytes > $1.reclaimableBytes }
        Self.applyAutoSelect(groups: &groups, rule: "keep_largest", allowRemoveAll: settings.allowRemoveAllCopies)
        onProgress(ScanProgress(phase: "Completed", scannedFiles: entries.count, candidateFiles: hashed.count, progress: 1.0, currentPath: ""))
        return groups
    }

    static func normalizedAudioStem(_ name: String) -> String {
        let base = (name as NSString).deletingPathExtension.lowercased()
        let cleaned = base.replacingOccurrences(of: "[^a-z0-9]+", with: " ", options: .regularExpression)
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func stringSimilarity(_ a: String, _ b: String) -> Int {
        if a == b { return 100 }
        if a.isEmpty || b.isEmpty { return 0 }
        let ca = Array(a.utf8)
        let cb = Array(b.utf8)
        let n = ca.count
        let m = cb.count
        var prev = Array(0...m)
        var curr = [Int](repeating: 0, count: m + 1)
        for i in 1...n {
            curr[0] = i
            let ai = ca[i - 1]
            for j in 1...m {
                let cost = (ai == cb[j - 1]) ? 0 : 1
                curr[j] = min(prev[j] + 1, min(curr[j - 1] + 1, prev[j - 1] + cost))
            }
            swap(&prev, &curr)
        }
        let maxLen = max(n, m)
        return max(0, Int(round(Double(maxLen - prev[m]) * 100.0 / Double(maxLen))))
    }

    func scanSimilarAudio(
        roots: [String],
        settings: DSSettings,
        threshold: Int,
        onProgress: @escaping (ScanProgress) -> Void
    ) -> [DuplicateGroup] {
        resetCancel()
        let walked = walkFiles(roots: roots, settings: settings, allowedExtensions: DSConstants.audioExtensions, onProgress: onProgress)
        let entries = walked.entries
        guard entries.count > 1 else { return [] }

        let stems = entries.map { Self.normalizedAudioStem($0.name) }
        var visited = [Bool](repeating: false, count: entries.count)
        var groups: [DuplicateGroup] = []

        for i in 0..<entries.count {
            if isCancelled { break }
            if visited[i] { continue }
            var cluster: [(Int, Int)] = [(i, 100)]
            for j in (i + 1)..<entries.count where !visited[j] {
                let nameSim = Self.stringSimilarity(stems[i], stems[j])
                let maxSz = max(entries[i].size, entries[j].size)
                let sizeSim = maxSz > 0 ? Int(round(Double(min(entries[i].size, entries[j].size)) * 100.0 / Double(maxSz))) : 100
                let combined = Int(round(Double(nameSim) * 0.72 + Double(sizeSim) * 0.28))
                if combined >= threshold {
                    cluster.append((j, combined))
                    visited[j] = true
                }
            }
            if cluster.count > 1 {
                visited[i] = true
                let items = cluster.map { (idx, sim) -> DuplicateFileItem in
                    let e = entries[idx]
                    return DuplicateFileItem(
                        path: e.path,
                        name: e.name,
                        dirPath: e.dirPath,
                        size: e.size,
                        mtime: e.mtime,
                        category: "Audio",
                        selected: false,
                        isProtected: Self.isProtectedPath(e.path, protectedDirs: settings.protectedDirs),
                        similarity: sim
                    )
                }.sorted { $0.size > $1.size }
                groups.append(DuplicateGroup(
                    id: String(UUID().uuidString.prefix(10)),
                    hash: "Audio ~\(stems[i])",
                    size: items.first?.size ?? 0,
                    category: "Audio",
                    files: items
                ))
            }
        }

        groups.sort { $0.reclaimableBytes > $1.reclaimableBytes }
        Self.applyAutoSelect(groups: &groups, rule: "keep_largest", allowRemoveAll: settings.allowRemoveAllCopies)
        onProgress(ScanProgress(phase: "Completed", scannedFiles: entries.count, candidateFiles: entries.count, progress: 1.0, currentPath: ""))
        return groups
    }

    // MARK: - 5. Similar Folders Engine (Fast Concurrent Size-Filtered Jaccard)

    func findSimilarFolders(roots: [String], settings: DSSettings, minSimilarity: Int) -> [SimilarFolderPair] {
        resetCancel()
        let walked = walkFiles(roots: roots, settings: settings)
        var dirToFiles: [String: [ScannedEntry]] = [:]
        var sizeCounts: [Int64: Int] = [:]
        for e in walked.entries {
            dirToFiles[e.dirPath, default: []].append(e)
            sizeCounts[e.size, default: 0] += 1
        }
        let dirs = dirToFiles.keys.filter { (dirToFiles[$0]?.count ?? 0) >= 2 }.sorted()
        guard dirs.count >= 2 else { return [] }

        let lock = NSLock()
        var dirHashes: [String: [SizeDigestKey: Int64]] = [:]
        let workers = max(2, min(settings.workers, min(ProcessInfo.processInfo.activeProcessorCount, dirs.count)))

        DispatchQueue.concurrentPerform(iterations: workers) { wIdx in
            var buf = [UInt8](repeating: 0, count: DSConstants.partialHashBytes)
            var idx = wIdx
            while idx < dirs.count {
                if self.isCancelled { break }
                let d = dirs[idx]
                var map: [SizeDigestKey: Int64] = [:]
                for e in dirToFiles[d] ?? [] {
                    // Only hash files whose size exists more than once!
                    guard (sizeCounts[e.size] ?? 0) > 1 else { continue }
                    if let dg = self.partialSHA256Digest(path: e.path, size: e.size, buf: &buf) {
                        map[SizeDigestKey(size: e.size, digest: dg)] = e.size
                    }
                }
                if !map.isEmpty {
                    lock.lock()
                    dirHashes[d] = map
                    lock.unlock()
                }
                idx += workers
            }
        }

        let validDirs = Array(dirHashes.keys).sorted()
        var pairs: [SimilarFolderPair] = []
        for i in 0..<validDirs.count {
            for j in (i + 1)..<validDirs.count {
                let dA = validDirs[i], dB = validDirs[j]
                if dA.hasPrefix(dB + "/") || dB.hasPrefix(dA + "/") { continue }
                guard let mA = dirHashes[dA], let mB = dirHashes[dB] else { continue }
                let setA = Set(mA.keys), setB = Set(mB.keys)
                let shared = setA.intersection(setB)
                guard !shared.isEmpty else { continue }
                let totalA = dirToFiles[dA]?.count ?? setA.count
                let totalB = dirToFiles[dB]?.count ?? setB.count
                let unionCount = max(1, totalA + totalB - shared.count)
                let sim = Int(round(Double(shared.count) * 100.0 / Double(unionCount)))
                if sim >= minSimilarity {
                    let bytes = shared.reduce(Int64(0)) { $0 + (mA[$1] ?? 0) }
                    pairs.append(SimilarFolderPair(
                        folderA: dA,
                        folderB: dB,
                        similarityPercent: sim,
                        sharedFiles: shared.count,
                        totalFilesA: totalA,
                        totalFilesB: totalB,
                        reclaimableBytes: bytes
                    ))
                }
            }
        }
        return pairs.sorted { $0.reclaimableBytes > $1.reclaimableBytes }
    }

    // MARK: - 6. Compare Two Folders

    func compareFolders(folderA: String, folderB: String, settings: DSSettings) -> FolderCompareResult {
        resetCancel()
        let urlA = URL(fileURLWithPath: folderA).standardizedFileURL
        let urlB = URL(fileURLWithPath: folderB).standardizedFileURL

        let walkA = walkFiles(roots: [urlA.path], settings: settings).entries
        let walkB = walkFiles(roots: [urlB.path], settings: settings).entries

        var mapA: [String: ScannedEntry] = [:]
        let prefA = urlA.path + "/"
        for e in walkA {
            let rel = e.path.hasPrefix(prefA) ? String(e.path.dropFirst(prefA.count)) : e.name
            mapA[rel] = e
        }
        var mapB: [String: ScannedEntry] = [:]
        let prefB = urlB.path + "/"
        for e in walkB {
            let rel = e.path.hasPrefix(prefB) ? String(e.path.dropFirst(prefB.count)) : e.name
            mapB[rel] = e
        }

        var identical: [(String, String, String, Int64)] = []
        var uniqueA: [(String, String, Int64)] = []
        var uniqueB: [(String, String, Int64)] = []
        var diffContent: [(String, String, String, Int64, Int64)] = []

        var bufA = [UInt8](repeating: 0, count: DSConstants.partialHashBytes)
        var bufB = [UInt8](repeating: 0, count: DSConstants.partialHashBytes)

        for (rel, eA) in mapA {
            if let eB = mapB[rel] {
                if eA.size == eB.size && partialSHA256Digest(path: eA.path, size: eA.size, buf: &bufA) == partialSHA256Digest(path: eB.path, size: eB.size, buf: &bufB) {
                    identical.append((rel, eA.path, eB.path, eA.size))
                } else {
                    diffContent.append((rel, eA.path, eB.path, eA.size, eB.size))
                }
            } else {
                uniqueA.append((rel, eA.path, eA.size))
            }
        }
        for (rel, eB) in mapB where mapA[rel] == nil {
            uniqueB.append((rel, eB.path, eB.size))
        }

        return FolderCompareResult(
            folderA: urlA.path,
            folderB: urlB.path,
            identicalInBoth: identical.sorted { $0.0 < $1.0 },
            uniqueToA: uniqueA.sorted { $0.0 < $1.0 },
            uniqueToB: uniqueB.sorted { $0.0 < $1.0 },
            differentContent: diffContent.sorted { $0.0 < $1.0 }
        )
    }
}

// MARK: - Priority Auto-Select, Smart Heaps, Photos Library, Intersection & Text Diff

extension DSScanEngine {
    static func applyAutoSelectEx(
        groups: inout [DuplicateGroup],
        rule: String,
        targetFolder: String = "",
        allowRemoveAll: Bool = false
    ) {
        let normTarget = (targetFolder as NSString).expandingTildeInPath
        for i in 0..<groups.count {
            let files = groups[i].files
            guard !files.isEmpty else { continue }

            if rule == "clear_all" {
                for j in 0..<files.count { groups[i].files[j].selected = false }
                continue
            }

            if rule == "select_in_folder", !normTarget.isEmpty {
                let prefix = normTarget.hasSuffix("/") ? normTarget : normTarget + "/"
                var matchedCount = 0
                for j in 0..<files.count {
                    let isInside = files[j].path == normTarget || files[j].path.hasPrefix(prefix)
                    let canSelect = isInside && !files[j].isProtected
                    groups[i].files[j].selected = canSelect
                    if canSelect { matchedCount += 1 }
                }
                if !allowRemoveAll && matchedCount == files.count && !files.isEmpty {
                    groups[i].files[0].selected = false
                }
                continue
            }

            var keepIdx = 0
            switch rule {
            case "keep_oldest":
                keepIdx = files.enumerated().min(by: { $0.element.mtime < $1.element.mtime })?.offset ?? 0
            case "keep_shortest_path":
                keepIdx = files.enumerated().min(by: { $0.element.path.count < $1.element.path.count })?.offset ?? 0
            case "keep_longest_path":
                keepIdx = files.enumerated().max(by: { $0.element.path.count < $1.element.path.count })?.offset ?? 0
            case "keep_shortest_name":
                keepIdx = files.enumerated().min(by: { $0.element.name.count < $1.element.name.count })?.offset ?? 0
            default: // keep_newest
                keepIdx = files.enumerated().max(by: { $0.element.mtime < $1.element.mtime })?.offset ?? 0
            }

            if let protIdx = files.firstIndex(where: { $0.isProtected }) {
                keepIdx = protIdx
            }

            for j in 0..<files.count {
                if files[j].isProtected && !allowRemoveAll {
                    groups[i].files[j].selected = false
                } else {
                    groups[i].files[j].selected = (j != keepIdx)
                }
            }
        }
    }

    static func applyPriorityAutoSelect(
        groups: inout [DuplicateGroup],
        priorityRules: [String],
        protectedDirs: [String],
        allowRemoveAll: Bool = false
    ) {
        let rules = priorityRules.isEmpty ? ["keep_newest", "keep_shortest_name", "keep_shortest_path"] : priorityRules
        for i in 0..<groups.count {
            let files = groups[i].files
            guard files.count > 1 else { continue }

            // Refresh protection flags
            for j in 0..<files.count {
                groups[i].files[j].isProtected = isProtectedPath(files[j].path, protectedDirs: protectedDirs)
            }

            // Pick keeper using priority chain tie-breakers
            let ranked = (0..<files.count).sorted { a, b in
                let fa = groups[i].files[a]
                let fb = groups[i].files[b]
                if fa.isProtected != fb.isProtected { return fa.isProtected }
                for r in rules {
                    switch r.trimmingCharacters(in: .whitespacesAndNewlines) {
                    case "keep_newest":
                        if fa.mtime != fb.mtime { return fa.mtime > fb.mtime }
                    case "keep_oldest":
                        if fa.mtime != fb.mtime { return fa.mtime < fb.mtime }
                    case "keep_shortest_path":
                        if fa.path.count != fb.path.count { return fa.path.count < fb.path.count }
                    case "keep_longest_path":
                        if fa.path.count != fb.path.count { return fa.path.count > fb.path.count }
                    case "keep_shortest_name":
                        if fa.name.count != fb.name.count { return fa.name.count < fb.name.count }
                    case "keep_largest":
                        if fa.size != fb.size { return fa.size > fb.size }
                    default:
                        break
                    }
                }
                return fa.path < fb.path
            }

            let keepIdx = ranked[0]
            for j in 0..<files.count {
                if groups[i].files[j].isProtected && !allowRemoveAll {
                    groups[i].files[j].selected = false
                } else {
                    groups[i].files[j].selected = (j != keepIdx)
                }
            }
        }
    }

    static func filterSmartHeap(
        groups: [DuplicateGroup],
        heapType: String,
        pattern: String = ""
    ) -> [DuplicateGroup] {
        switch heapType {
        case "large":
            return groups.filter { $0.size >= 10 * 1024 * 1024 }
        case "same_folder":
            return groups.filter { g in
                let dirs = Set(g.files.map { $0.dirPath })
                return dirs.count == 1 && g.files.count > 1
            }
        case "old":
            let cutoff = Date().timeIntervalSince1970 - 30.0 * 86400.0
            return groups.filter { g in g.files.contains(where: { $0.mtime < cutoff }) }
        case "media":
            let mediaCats: Set<String> = ["Images", "Videos", "Audio"]
            return groups.filter { mediaCats.contains($0.category) }
        case "pattern":
            let q = pattern.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !q.isEmpty else { return groups }
            return groups.filter { g in
                g.files.contains(where: { $0.name.lowercased().contains(q) || $0.path.lowercased().contains(q) })
            }
        default:
            return groups
        }
    }

    static func detectPhotosLibraries() -> [String] {
        let pictures = (NSHomeDirectory() as NSString).appendingPathComponent("Pictures")
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(atPath: pictures) else { return [] }
        var found: [String] = []
        for name in items where name.lowercased().hasSuffix(".photoslibrary") {
            let libPath = (pictures as NSString).appendingPathComponent(name)
            let originals = (libPath as NSString).appendingPathComponent("originals")
            let masters = (libPath as NSString).appendingPathComponent("Masters")
            if fm.fileExists(atPath: originals) {
                found.append(originals)
            } else if fm.fileExists(atPath: masters) {
                found.append(masters)
            }
        }
        return found
    }

    func foldersIntersection(folders: [String], settings: DSSettings) -> [DSIntersectionItem] {
        let cleanFolders = folders
            .map { ($0 as NSString).expandingTildeInPath }
            .filter { FileManager.default.fileExists(atPath: $0) }
        guard cleanFolders.count >= 2 else { return [] }

        var folderMaps: [[String: [ScannedEntry]]] = []
        for f in cleanFolders {
            let (entries, _) = walkFiles(roots: [f], settings: settings)
            var byHash: [String: [ScannedEntry]] = [:]
            for e in entries {
                if let h = fullSHA256(path: e.path) {
                    byHash[h, default: []].append(e)
                }
            }
            folderMaps.append(byHash)
        }

        var commonHashes = Set(folderMaps[0].keys)
        for m in folderMaps.dropFirst() {
            commonHashes.formIntersection(m.keys)
        }

        var out: [DSIntersectionItem] = []
        for h in commonHashes {
            var filesByFolder: [String: [String]] = [:]
            var sampleSize: Int64 = 0
            var sampleName = ""
            for (idx, f) in cleanFolders.enumerated() {
                let list = folderMaps[idx][h] ?? []
                if let first = list.first, sampleName.isEmpty {
                    sampleName = first.name
                    sampleSize = first.size
                }
                filesByFolder[f] = list.map { $0.path }
            }
            out.append(DSIntersectionItem(hash: h, size: sampleSize, fileName: sampleName, filesByFolder: filesByFolder))
        }
        return out.sorted { $0.size > $1.size }
    }

    static func diffTextFiles(pathA: String, pathB: String, maxBytes: Int = 262_144) -> [DSTextDiffLine] {
        let fm = FileManager.default
        guard let dataA = fm.contents(atPath: pathA),
              let dataB = fm.contents(atPath: pathB) else {
            return [DSTextDiffLine(kind: "header", text: "Unable to read one or both files.")]
        }
        let sliceA = dataA.prefix(maxBytes)
        let sliceB = dataB.prefix(maxBytes)
        guard let strA = String(data: sliceA, encoding: .utf8) ?? String(data: sliceA, encoding: .isoLatin1),
              let strB = String(data: sliceB, encoding: .utf8) ?? String(data: sliceB, encoding: .isoLatin1) else {
            return [DSTextDiffLine(kind: "header", text: "Binary files cannot be diffed as text.")]
        }

        let linesA = strA.components(separatedBy: "\n")
        let linesB = strB.components(separatedBy: "\n")
        let limitA = Array(linesA.prefix(400))
        let limitB = Array(linesB.prefix(400))

        // Swift CollectionDifference (macOS 10.15+) for fast exact line-by-line diff!
        let diff = limitB.difference(from: limitA)
        var removedSet = Set<Int>()
        var insertedMap: [Int: [String]] = [:]
        for change in diff {
            switch change {
            case .remove(let offset, _, _):
                removedSet.insert(offset)
            case .insert(let offset, let element, _):
                insertedMap[offset, default: []].append(element)
            }
        }

        var result: [DSTextDiffLine] = [
            DSTextDiffLine(kind: "header", text: "--- A: \(pathA)"),
            DSTextDiffLine(kind: "header", text: "+++ B: \(pathB)")
        ]

        var idxA = 0
        var idxB = 0
        while idxA < limitA.count || idxB < limitB.count {
            if idxA < limitA.count && removedSet.contains(idxA) {
                result.append(DSTextDiffLine(kind: "del", text: "- \(limitA[idxA])"))
                idxA += 1
            } else if let ins = insertedMap[idxB] {
                for line in ins {
                    result.append(DSTextDiffLine(kind: "add", text: "+ \(line)"))
                }
                idxB += ins.count
            } else if idxA < limitA.count && idxB < limitB.count {
                result.append(DSTextDiffLine(kind: "context", text: "  \(limitA[idxA])"))
                idxA += 1
                idxB += 1
            } else if idxA < limitA.count {
                result.append(DSTextDiffLine(kind: "del", text: "- \(limitA[idxA])"))
                idxA += 1
            } else {
                result.append(DSTextDiffLine(kind: "add", text: "+ \(limitB[idxB])"))
                idxB += 1
            }
        }
        return result
    }
}
