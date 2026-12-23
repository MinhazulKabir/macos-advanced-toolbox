import Foundation
import AppKit
import ImageIO

// MARK: - Constants & Utilities

enum DSConstants {
    static let appName = "DupSweep"
    static let appVersion = "2.1.0"
    static let bundleId = "com.dupsweep.mac"

    static let partialHashBytes = 8192        // 8 KB head + mid + tail
    static let fullHashChunkBytes = 4_194_304 // 4 MB NVMe-optimized chunk

    static let defaultExcludeDirs: [String] = [
        ".git", ".svn", ".hg", "node_modules", "__pycache__", ".Trash",
        ".Spotlight-V100", ".fseventsd", ".DocumentRevisions-V100",
        ".TemporaryItems", ".DS_Store", "DerivedData", ".venv", "venv"
    ]

    static let defaultExcludeFiles: Set<String> = [
        ".DS_Store", "Thumbs.db", "desktop.ini", ".localized"
    ]

    static let imageExtensions: Set<String> = [
        "jpg", "jpeg", "png", "bmp", "gif", "webp", "tiff", "tif", "heic", "heif", "avif", "raw", "cr2", "nef", "arw", "dng"
    ]

    static let audioExtensions: Set<String> = [
        "mp3", "wav", "flac", "aac", "m4a", "ogg", "wma", "opus", "aiff"
    ]

    static let categoryMap: [String: String] = {
        var map: [String: String] = [:]
        let groups: [(String, [String])] = [
            ("Images", ["jpg", "jpeg", "png", "gif", "webp", "heic", "heif", "bmp", "tiff", "tif", "svg", "ico", "raw", "cr2", "nef", "arw", "dng"]),
            ("Videos", ["mp4", "mkv", "mov", "avi", "wmv", "flv", "webm", "m4v", "mpeg", "mpg", "3gp", "ts"]),
            ("Audio", ["mp3", "wav", "flac", "aac", "m4a", "ogg", "wma", "opus", "aiff"]),
            ("Documents", ["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "rtf", "csv", "odt", "ods", "odp", "epub", "md", "pages", "numbers", "key"]),
            ("Archives", ["zip", "rar", "7z", "tar", "gz", "bz2", "xz", "tgz", "tbz2", "zst"]),
            ("Code", ["py", "js", "ts", "jsx", "tsx", "swift", "c", "cpp", "h", "hpp", "java", "go", "rs", "rb", "php", "html", "css", "scss", "json", "yaml", "yml", "toml", "xml", "sql", "sh", "zsh"]),
            ("Apps", ["dmg", "pkg", "iso", "exe", "msi", "deb", "rpm", "apk", "ipa"])
        ]
        for (cat, exts) in groups {
            for e in exts { map[e] = cat }
        }
        return map
    }()

    static let allCategories = ["All", "Images", "Videos", "Audio", "Documents", "Archives", "Code", "Apps", "Other"]

    static func detectCategory(path: String) -> String {
        let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
        if ext.isEmpty { return "Other" }
        return categoryMap[ext] ?? "Other"
    }

    static func formatSize(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 B" }
        let units = ["B", "KB", "MB", "GB", "TB"]
        var val = Double(bytes)
        var idx = 0
        while val >= 1024.0 && idx < units.count - 1 {
            val /= 1024.0
            idx += 1
        }
        return idx == 0 ? "\(Int(val)) B" : String(format: "%.2f %@", val, units[idx])
    }

    static func formatDate(_ timestamp: TimeInterval) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: Date(timeIntervalSince1970: timestamp))
    }

    static func uniqueDestPath(targetDir: URL, filename: String) -> URL {
        let fm = FileManager.default
        let base = targetDir.appendingPathComponent(filename)
        if !fm.fileExists(atPath: base.path) { return base }
        let stem = base.deletingPathExtension().lastPathComponent
        let ext = base.pathExtension
        var idx = 1
        while true {
            let name = ext.isEmpty ? "\(stem) (\(idx))" : "\(stem) (\(idx)).\(ext)"
            let cand = targetDir.appendingPathComponent(name)
            if !fm.fileExists(atPath: cand.path) { return cand }
            idx += 1
        }
    }
}

// MARK: - NSColor Hex Helper & Theme System (Exact Nektony #F7F8FC / #1E96EB Design)

extension NSColor {
    convenience init(hex: String, alpha: CGFloat = 1.0) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var rgb: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&rgb)
        let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
        let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
        let b = CGFloat(rgb & 0xFF) / 255.0
        self.init(srgbRed: r, green: g, blue: b, alpha: alpha)
    }
}

struct DSTheme {
    let isDark: Bool
    let bg: NSColor
    let sidebarBg: NSColor
    let cardBg: NSColor
    let cardAltBg: NSColor
    let text: NSColor
    let secondaryText: NSColor
    let muted: NSColor
    let border: NSColor
    let borderStrong: NSColor
    let accent: NSColor
    let accentTint: NSColor
    let danger: NSColor
    let success: NSColor
    let successSoft: NSColor
    let star: NSColor

    static let light = DSTheme(
        isDark: false,
        bg: NSColor(hex: "#FFFFFF"),
        sidebarBg: NSColor(hex: "#F7F8FC"),
        cardBg: NSColor(hex: "#FFFFFF"),
        cardAltBg: NSColor(hex: "#F7F8FC"),
        text: NSColor(hex: "#1D1D1F"),
        secondaryText: NSColor(hex: "#3A3A3C"),
        muted: NSColor(hex: "#6E6E73"),
        border: NSColor(hex: "#E6EAF0"),
        borderStrong: NSColor(hex: "#D1D8E2"),
        accent: NSColor(hex: "#1E96EB"),
        accentTint: NSColor(hex: "#EBF7FF"),
        danger: NSColor(hex: "#F54B4B"),
        success: NSColor(hex: "#2ED17F"),
        successSoft: NSColor(hex: "#E6F9EF"),
        star: NSColor(hex: "#FFA91A")
    )

    static let dark = DSTheme(
        isDark: true,
        bg: NSColor(hex: "#141820"),
        sidebarBg: NSColor(hex: "#1A202B"),
        cardBg: NSColor(hex: "#1E2532"),
        cardAltBg: NSColor(hex: "#19202B"),
        text: NSColor(hex: "#ECEFF4"),
        secondaryText: NSColor(hex: "#C5CEDB"),
        muted: NSColor(hex: "#8E99AB"),
        border: NSColor(hex: "#2A3342"),
        borderStrong: NSColor(hex: "#39465C"),
        accent: NSColor(hex: "#38A8FF"),
        accentTint: NSColor(hex: "#1C3550"),
        danger: NSColor(hex: "#FF6464"),
        success: NSColor(hex: "#34D399"),
        successSoft: NSColor(hex: "#16382B"),
        star: NSColor(hex: "#FBBF24")
    )

    static func forName(_ name: String) -> DSTheme {
        return name == "dark" ? .dark : .light
    }
}

// MARK: - Settings & Data Models

struct DSSettings: Codable {
    var theme: String = "dark"
    var minSizeBytes: Int64 = 1
    var maxSizeBytes: Int64 = 0
    var workers: Int = 4
    var includeHidden: Bool = false
    var followSymlinks: Bool = false
    var scanPackages: Bool = false
    var allowRemoveAllCopies: Bool = false
    var defaultDeleteMode: String = "trash"
    var similarityThreshold: Int = 88
    var audioSimilarityThreshold: Int = 80
    var folderSimilarityMin: Int = 50
    var defaultAutoSelectRule: String = "keep_newest"
    var priorityChain: [String] = ["keep_newest", "keep_shortest_name", "keep_shortest_path"]
    var customMoveDir: String = ""
    var excludeDirs: [String] = DSConstants.defaultExcludeDirs
    var excludeExtensions: [String] = []
    var protectedDirs: [String] = []
}

struct DuplicateFileItem: Codable {
    let path: String
    let name: String
    let dirPath: String
    let size: Int64
    let mtime: TimeInterval
    let category: String
    var selected: Bool = false
    var isProtected: Bool = false
    var similarity: Int = 100
    var dimensions: String = ""
}

struct DuplicateGroup: Codable {
    let id: String
    let hash: String
    let size: Int64
    let category: String
    var files: [DuplicateFileItem]

    var reclaimableBytes: Int64 {
        guard files.count > 1 else { return 0 }
        return size * Int64(files.count - 1)
    }

    var selectedCount: Int {
        files.filter { $0.selected }.count
    }

    var selectedBytes: Int64 {
        files.filter { $0.selected }.reduce(0) { $0 + $1.size }
    }
}

struct ScanProgress {
    var phase: String
    var scannedFiles: Int
    var candidateFiles: Int
    var progress: Double
    var currentPath: String
}

struct ScanResult: Codable {
    let id: String
    let timestamp: TimeInterval
    let roots: [String]
    let totalFilesScanned: Int
    let totalBytesScanned: Int64
    let durationSec: Double
    var groups: [DuplicateGroup]

    var totalDuplicateFiles: Int {
        groups.reduce(0) { $0 + max(0, $1.files.count - 1) }
    }

    var totalReclaimableBytes: Int64 {
        groups.reduce(0) { $0 + $1.reclaimableBytes }
    }

    var categoryBreakdown: [(category: String, bytes: Int64, count: Int)] {
        var map: [String: (Int64, Int)] = [:]
        for g in groups {
            let cur = map[g.category] ?? (0, 0)
            map[g.category] = (cur.0 + g.reclaimableBytes, cur.1 + max(0, g.files.count - 1))
        }
        return map.map { ($0.key, $0.value.0, $0.value.1) }.sorted { $0.bytes > $1.bytes }
    }
}

struct SimilarFolderPair: Codable {
    let folderA: String
    let folderB: String
    let similarityPercent: Int
    let sharedFiles: Int
    let totalFilesA: Int
    let totalFilesB: Int
    let reclaimableBytes: Int64
}

struct FolderCompareResult {
    let folderA: String
    let folderB: String
    let identicalInBoth: [(relPath: String, pathA: String, pathB: String, size: Int64)]
    let uniqueToA: [(relPath: String, path: String, size: Int64)]
    let uniqueToB: [(relPath: String, path: String, size: Int64)]
    let differentContent: [(relPath: String, pathA: String, pathB: String, sizeA: Int64, sizeB: Int64)]
}

struct HistoryRecord: Codable {
    let id: String
    var batchId: String = ""
    let timestamp: TimeInterval
    let action: String          // "trash", "move", "hardlink", "delete", "merge"
    let originalPath: String
    let destinationPath: String
    let size: Int64
    var restored: Bool
}

struct ScanSessionSummary: Codable {
    let id: String
    let timestamp: TimeInterval
    let roots: [String]
    let groupCount: Int
    let duplicateCount: Int
    let reclaimableBytes: Int64
}

// MARK: - Pure Apple ImageIO Loader & Perceptual dHash Fingerprinter

final class DSImageIO {
    static let shared = DSImageIO()
    private let thumbCache = NSCache<NSString, NSImage>()

    private init() {
        thumbCache.countLimit = 180
    }

    func loadAppIcon(size: NSSize) -> NSImage? {
        if let resURL = Bundle.main.resourceURL {
            for rel in ["icons/app_icon_512.png", "icons/app_icon_128.png", "AppIcon.icns"] {
                let u = resURL.appendingPathComponent(rel)
                if FileManager.default.fileExists(atPath: u.path),
                   let img = loadThumbnail(url: u, maxPixel: Int(max(size.width, size.height) * 2)) ?? NSImage(contentsOf: u) {
                    img.size = size
                    return img
                }
            }
        }
        return NSApp.applicationIconImage
    }

    func loadThumbnail(url: URL, maxPixel: Int = 320) -> NSImage? {
        let key = "\(url.path)#\(maxPixel)" as NSString
        if let cached = thumbCache.object(forKey: key) {
            return cached
        }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        thumbCache.setObject(img, forKey: key)
        return img
    }

    private let thumbQueue = DispatchQueue(label: "com.dupsweep.thumbs", qos: .utility, attributes: .concurrent)

    func loadThumbnailAsync(path: String, maxPixel: Int = 96, completion: @escaping (NSImage?) -> Void) {
        let key = "\(path)#\(maxPixel)" as NSString
        if let cached = thumbCache.object(forKey: key) {
            completion(cached)
            return
        }
        thumbQueue.async { [weak self] in
            guard let self = self else { return }
            let img = self.loadThumbnail(url: URL(fileURLWithPath: path), maxPixel: maxPixel)
            DispatchQueue.main.async {
                completion(img)
            }
        }
    }

    func imageDimensions(url: URL) -> String {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int else {
            return ""
        }
        return "\(w)×\(h)"
    }

    /// Computes a 64-bit Difference Hash (dHash) using pure Apple ImageIO + CoreGraphics (zero dependencies).
    func computeDHash(url: URL) -> UInt64? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 64
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }

        let width = 9
        let height = 8
        var pixels = [UInt8](repeating: 0, count: width * height)
        let cs = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }

        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))

        var hash: UInt64 = 0
        var bit: UInt64 = 1
        for y in 0..<height {
            let row = y * width
            for x in 0..<(width - 1) {
                if pixels[row + x] > pixels[row + x + 1] {
                    hash |= bit
                }
                bit <<= 1
            }
        }
        return hash
    }

    /// Accurate & fast single-pass photo fingerprint using hardware 8x subsampling (avoids EXIF letterbox mismatch)
    /// and computes both 64-bit dHash (gradient) and 64-bit aHash (structure) in one pass.
    func computeFastPhotoFingerprint(url: URL) -> (dhash: UInt64, ahash: UInt64, dims: String)? {
        let srcOpts: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let src = CGImageSourceCreateWithURL(url as CFURL, srcOpts as CFDictionary) else { return nil }

        var dims = ""
        if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
           let pw = props[kCGImagePropertyPixelWidth] as? Int,
           let ph = props[kCGImagePropertyPixelHeight] as? Int, pw > 0, ph > 0 {
            dims = "\(pw)×\(ph)"
        }

        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 32,
            kCGImageSourceSubsampleFactor: 8,
            kCGImageSourceShouldCache: false,
            kCGImageSourceShouldCacheImmediately: false
        ]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }

        let width = 9
        let height = 8
        var pixels = [UInt8](repeating: 0, count: width * height)
        let cs = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }

        ctx.interpolationQuality = .low
        ctx.draw(thumb, in: CGRect(x: 0, y: 0, width: width, height: height))

        var dhash: UInt64 = 0
        var bit: UInt64 = 1
        var sum: Int = 0
        for y in 0..<height {
            let row = y * width
            for x in 0..<(width - 1) {
                let p = pixels[row + x]
                sum += Int(p)
                if p > pixels[row + x + 1] {
                    dhash |= bit
                }
                bit <<= 1
            }
        }
        let avg = sum / 64
        var ahash: UInt64 = 0
        bit = 1
        for y in 0..<height {
            let row = y * width
            for x in 0..<(width - 1) {
                if Int(pixels[row + x]) >= avg {
                    ahash |= bit
                }
                bit <<= 1
            }
        }
        return (dhash, ahash, dims)
    }

    static func combinedPhotoSimilarity(dA: UInt64, aA: UInt64, dB: UInt64, aB: UInt64) -> Int {
        let dDiff = (dA ^ dB).nonzeroBitCount
        let aDiff = (aA ^ aB).nonzeroBitCount
        let dSim = Int(round(Double(64 - dDiff) * 100.0 / 64.0))
        let aSim = Int(round(Double(64 - aDiff) * 100.0 / 64.0))
        return max(0, max(dSim, aSim))
    }

    static func similarityPercent(hashA: UInt64, hashB: UInt64) -> Int {
        let diff = (hashA ^ hashB).nonzeroBitCount
        return max(0, Int(round(Double(64 - diff) * 100.0 / 64.0)))
    }
}


// MARK: - Category Colors & Advanced Merge / Diff Models

extension DSConstants {
    static func categoryColor(_ category: String) -> NSColor {
        switch category {
        case "Images":    return NSColor(hex: "#1E96EB")
        case "Videos":    return NSColor(hex: "#9B51E0")
        case "Audio":     return NSColor(hex: "#FF6B6B")
        case "Documents": return NSColor(hex: "#2ED17F")
        case "Archives":  return NSColor(hex: "#FFA91A")
        case "Code":      return NSColor(hex: "#00B8D9")
        case "Apps":      return NSColor(hex: "#FF4D8D")
        default:          return NSColor(hex: "#8E96A4")
        }
    }
}

struct DSIntersectionItem {
    let hash: String
    let size: Int64
    let fileName: String
    let filesByFolder: [String: [String]]
}

struct DSMergePlanItem {
    let action: String      // "copy", "move", "overwrite", "rename", "skip"
    let relPath: String
    let sourcePath: String
    let destPath: String
    let size: Int64
    let reason: String
}

struct DSMergeSummary {
    let dryRun: Bool
    var copied: Int = 0
    var moved: Int = 0
    var skipped: Int = 0
    var renamed: Int = 0
    var bytesTransferred: Int64 = 0
    var items: [DSMergePlanItem] = []
    var errors: [String] = []
}

struct DSTextDiffLine {
    let kind: String        // "context", "add", "del", "header"
    let text: String
}


// MARK: - Dynamic Light & Dark Mode Semantic Palette

enum DSColors {
    static func dynamic(light: String, dark: String) -> NSColor {
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        }
    }

    static let windowBg       = dynamic(light: "#FFFFFF", dark: "#16171C")
    static let sidebarBg      = dynamic(light: "#F5F6FA", dark: "#1D1F26")
    static let cardBg         = dynamic(light: "#F8F9FC", dark: "#22242D")
    static let cardAccentBg   = dynamic(light: "#EFF8FF", dark: "#18293A")
    static let border         = dynamic(light: "#E5E8F0", dark: "#313542")
    static let accentBorder   = dynamic(light: "#B9E0FC", dark: "#215B8C")
    static let textPrimary    = dynamic(light: "#1F2430", dark: "#F2F4F8")
    static let textSecondary  = dynamic(light: "#6C7488", dark: "#9BA3B5")
    static let navHover       = dynamic(light: "#ECEFF6", dark: "#2A2D38")
    static let navSelectedBg  = dynamic(light: "#E6F4FE", dark: "#1A354E")
    static let navSelectedFg  = dynamic(light: "#0D7AD0", dark: "#4CB5FF")
    static let trackBg        = dynamic(light: "#E8ECF4", dark: "#2E3240")
    static let dropStroke     = dynamic(light: "#D2D7E5", dark: "#3D4354")
    static let congratsBg     = dynamic(light: "#E8FAF0", dark: "#153326")
    static let congratsFg     = dynamic(light: "#0F6E3B", dark: "#4CE596")
    static let accentBlue     = NSColor(hex: "#1E96EB")
}

final class DSThemedView: NSView {
    var bgColor: NSColor
    var borderColor: NSColor?
    var cornerRadius: CGFloat
    var borderWidth: CGFloat

    init(bg: NSColor, border: NSColor? = nil, radius: CGFloat = 0, borderWidth: CGFloat = 0) {
        self.bgColor = bg
        self.borderColor = border
        self.cornerRadius = radius
        self.borderWidth = borderWidth
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = bgColor.cgColor
            layer?.cornerRadius = cornerRadius
            layer?.borderWidth = borderWidth
            layer?.borderColor = borderColor?.cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
