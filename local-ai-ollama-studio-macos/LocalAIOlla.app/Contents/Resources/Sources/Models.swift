import AppKit
import Foundation
import ImageIO

enum OllaConstants {
    static let appName = "LocalAIOlla"
    static let appVersion = "3.2.0"
    static let bundleID = "com.localaiolla.desktop"
    static let ipcActivateNotification = Notification.Name("com.localaiolla.desktop.activate")
    static let defaultOllamaURL = "http://127.0.0.1:11434"

    static let defaultAgentSystemPrompt = """
    You are LocalAIOlla, a full-access offline software engineering AI running locally on macOS via Ollama.
    You have direct tools to inspect the project tree, read files, write files, apply surgical edits, create folders, move/rename, delete, search code, and run terminal commands inside the active project workspace.
    Work methodically: inspect existing files first, make clean minimal changes, verify with tests or build commands when appropriate, and summarize clearly what you built or changed.
    """

    static let defaultChatSystemPrompt = """
    You are LocalAIOlla, a fast, helpful, 100% offline AI assistant powered by local Ollama models on macOS.
    Provide clear, accurate, well-structured answers and clean code examples.
    """

    static let quickPullModels: [String] = [
        "qwen2.5-coder:7b",
        "qwen2.5-coder:3b",
        "llama3.2:3b",
        "deepseek-r1:8b"
    ]

    static let ignoredDirs: Set<String> = [
        ".git", "node_modules", "__pycache__", ".venv", "venv",
        ".DS_Store", ".idea", ".next", ".nuxt", "target",
        ".pytest_cache", ".mypy_cache", ".build", "DerivedData"
    ]

    static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "webp", "gif", "heic", "bmp", "tiff"
    ]
}

// MARK: - Settings & Models

struct OllaSettings: Codable {
    var ollamaURL: String
    var temperature: Double
    var numCtx: Int
    var maxAgentSteps: Int
    var agentSystemPrompt: String
    var chatSystemPrompt: String
    var darkMode: Bool
    var lastWorkspace: String
    var lastModel: String
    var lastMode: String // "agent" or "chat"
    var autoRunTools: Bool

    static func defaults(defaultWorkspace: String) -> OllaSettings {
        OllaSettings(
            ollamaURL: OllaConstants.defaultOllamaURL,
            temperature: 0.3,
            numCtx: 16384,
            maxAgentSteps: 20,
            agentSystemPrompt: OllaConstants.defaultAgentSystemPrompt,
            chatSystemPrompt: OllaConstants.defaultChatSystemPrompt,
            darkMode: true,
            lastWorkspace: defaultWorkspace,
            lastModel: "",
            lastMode: "agent",
            autoRunTools: true
        )
    }
}

struct OllaAttachment: Codable {
    let id: String
    let name: String
    let path: String
    let isImage: Bool
    let base64Image: String?
    let textContent: String?
}

struct OllaToolAction: Codable {
    let id: String
    let tool: String
    let argumentsSummary: String
    let ok: Bool
    let output: String
}

struct OllaMessage: Codable {
    let id: String
    let role: String // "user" | "assistant" | "system"
    var content: String
    var thinking: String
    var toolActions: [OllaToolAction]
    var attachmentNames: [String]
    let createdAt: Date

    init(
        id: String = UUID().uuidString,
        role: String,
        content: String,
        thinking: String = "",
        toolActions: [OllaToolAction] = [],
        attachmentNames: [String] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.thinking = thinking
        self.toolActions = toolActions
        self.attachmentNames = attachmentNames
        self.createdAt = createdAt
    }
}

struct OllaChatSession: Codable {
    let id: String
    var title: String
    var mode: String // "agent" | "chat"
    var model: String
    var workspace: String
    var pinned: Bool
    let createdAt: Date
    var updatedAt: Date
    var messages: [OllaMessage]

    init(
        id: String = UUID().uuidString,
        title: String,
        mode: String,
        model: String,
        workspace: String,
        pinned: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        messages: [OllaMessage] = []
    ) {
        self.id = id
        self.title = title
        self.mode = mode
        self.model = model
        self.workspace = workspace
        self.pinned = pinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.messages = messages
    }
}

struct OllaPersistedState: Codable {
    var settings: OllaSettings
    var recentProjects: [String]
    var chats: [OllaChatSession]
}

struct OllaLocalModel {
    let name: String
    let sizeBytes: Int64
    let modifiedAt: String
    let parameterSize: String
    let quantization: String

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

final class OllaFileNode: NSObject {
    let name: String
    let relativePath: String
    let fullPath: String
    let isDirectory: Bool
    var children: [OllaFileNode]

    init(name: String, relativePath: String, fullPath: String, isDirectory: Bool, children: [OllaFileNode] = []) {
        self.name = name
        self.relativePath = relativePath
        self.fullPath = fullPath
        self.isDirectory = isDirectory
        self.children = children
    }
}

struct OllaEditorTab {
    let relativePath: String
    let fullPath: String
    var content: String
    var savedContent: String

    var name: String {
        (relativePath as NSString).lastPathComponent
    }

    var isDirty: Bool {
        content != savedContent
    }
}

// MARK: - High-Contrast Crisp Dark & Light Palette (WCAG AAA Clarity)

enum OllaTheme {
    static var isDark: Bool = true

    static var windowBg: NSColor {
        isDark ? NSColor(calibratedRed: 0.043, green: 0.059, blue: 0.090, alpha: 1.0)
               : NSColor(calibratedRed: 0.945, green: 0.961, blue: 0.976, alpha: 1.0)
    }

    static var sidebarBg: NSColor {
        isDark ? NSColor(calibratedRed: 0.071, green: 0.094, blue: 0.149, alpha: 1.0)
               : NSColor(calibratedRed: 0.898, green: 0.925, blue: 0.961, alpha: 1.0)
    }

    static var cardBg: NSColor {
        isDark ? NSColor(calibratedRed: 0.098, green: 0.133, blue: 0.204, alpha: 1.0)
               : NSColor(calibratedRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
    }

    static var elevatedBg: NSColor {
        isDark ? NSColor(calibratedRed: 0.133, green: 0.180, blue: 0.271, alpha: 1.0)
               : NSColor(calibratedRed: 0.910, green: 0.933, blue: 0.969, alpha: 1.0)
    }

    static var elevatedHover: NSColor {
        isDark ? NSColor(calibratedRed: 0.173, green: 0.231, blue: 0.341, alpha: 1.0)
               : NSColor(calibratedRed: 0.847, green: 0.886, blue: 0.941, alpha: 1.0)
    }

    static var inputBg: NSColor {
        isDark ? NSColor(calibratedRed: 0.055, green: 0.078, blue: 0.125, alpha: 1.0)
               : NSColor(calibratedRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
    }

    static var trackBg: NSColor {
        isDark ? NSColor(calibratedRed: 0.047, green: 0.067, blue: 0.110, alpha: 1.0)
               : NSColor(calibratedRed: 0.855, green: 0.890, blue: 0.941, alpha: 1.0)
    }

    static var pillActiveBg: NSColor {
        isDark ? NSColor(calibratedRed: 0.165, green: 0.224, blue: 0.341, alpha: 1.0)
               : NSColor(calibratedRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
    }

    static var editorBg: NSColor {
        isDark ? NSColor(calibratedRed: 0.043, green: 0.059, blue: 0.090, alpha: 1.0)
               : NSColor(calibratedRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
    }

    static var terminalBg: NSColor {
        isDark ? NSColor(calibratedRed: 0.031, green: 0.043, blue: 0.067, alpha: 1.0)
               : NSColor(calibratedRed: 0.075, green: 0.094, blue: 0.133, alpha: 1.0)
    }

    static var border: NSColor {
        isDark ? NSColor(calibratedRed: 0.220, green: 0.282, blue: 0.396, alpha: 1.0)
               : NSColor(calibratedRed: 0.722, green: 0.773, blue: 0.851, alpha: 1.0)
    }

    static var borderStrong: NSColor {
        isDark ? NSColor(calibratedRed: 0.310, green: 0.388, blue: 0.525, alpha: 1.0)
               : NSColor(calibratedRed: 0.561, green: 0.639, blue: 0.749, alpha: 1.0)
    }

    static var textPrimary: NSColor {
        isDark ? NSColor(calibratedRed: 0.973, green: 0.980, blue: 0.988, alpha: 1.0)
               : NSColor(calibratedRed: 0.043, green: 0.071, blue: 0.125, alpha: 1.0)
    }

    static var textSecondary: NSColor {
        isDark ? NSColor(calibratedRed: 0.725, green: 0.776, blue: 0.859, alpha: 1.0)
               : NSColor(calibratedRed: 0.231, green: 0.290, blue: 0.384, alpha: 1.0)
    }

    static var accent: NSColor {
        isDark ? NSColor(calibratedRed: 0.275, green: 0.557, blue: 0.988, alpha: 1.0)
               : NSColor(calibratedRed: 0.118, green: 0.392, blue: 0.878, alpha: 1.0)
    }

    static var accentHover: NSColor {
        isDark ? NSColor(calibratedRed: 0.365, green: 0.627, blue: 1.0, alpha: 1.0)
               : NSColor(calibratedRed: 0.086, green: 0.325, blue: 0.784, alpha: 1.0)
    }

    static var accentPurple: NSColor {
        isDark ? NSColor(calibratedRed: 0.635, green: 0.467, blue: 0.996, alpha: 1.0)
               : NSColor(calibratedRed: 0.443, green: 0.235, blue: 0.863, alpha: 1.0)
    }

    static var accentTeal: NSColor {
        isDark ? NSColor(calibratedRed: 0.118, green: 0.788, blue: 0.710, alpha: 1.0)
               : NSColor(calibratedRed: 0.047, green: 0.545, blue: 0.494, alpha: 1.0)
    }

    static var success: NSColor {
        isDark ? NSColor(calibratedRed: 0.204, green: 0.827, blue: 0.447, alpha: 1.0)
               : NSColor(calibratedRed: 0.078, green: 0.569, blue: 0.267, alpha: 1.0)
    }

    static var warning: NSColor {
        isDark ? NSColor(calibratedRed: 0.984, green: 0.690, blue: 0.141, alpha: 1.0)
               : NSColor(calibratedRed: 0.745, green: 0.443, blue: 0.020, alpha: 1.0)
    }

    static var danger: NSColor {
        isDark ? NSColor(calibratedRed: 0.969, green: 0.333, blue: 0.333, alpha: 1.0)
               : NSColor(calibratedRed: 0.808, green: 0.145, blue: 0.145, alpha: 1.0)
    }

    static var codeBlockBg: NSColor {
        isDark ? NSColor(calibratedRed: 0.055, green: 0.075, blue: 0.118, alpha: 1.0)
               : NSColor(calibratedRed: 0.922, green: 0.941, blue: 0.969, alpha: 1.0)
    }
}

final class OllaSurfaceView: NSView {
    var fillColorProvider: (() -> NSColor)?
    var borderColorProvider: (() -> NSColor)?
    var cornerRadiusValue: CGFloat = 0
    var borderWidthValue: CGFloat = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        guard let layer = self.layer else { return }
        if let fill = fillColorProvider?() {
            layer.backgroundColor = fill.cgColor
        }
        if let stroke = borderColorProvider?(), borderWidthValue > 0 {
            layer.borderColor = stroke.cgColor
            layer.borderWidth = borderWidthValue
        } else {
            layer.borderWidth = 0
        }
        layer.cornerRadius = cornerRadiusValue
    }

    func refreshTheme() {
        needsDisplay = true
        updateLayer()
    }
}


final class OllaDropSurfaceView: NSView {
    var fillColorProvider: (() -> NSColor)?
    var onDropURLs: (([URL]) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        registerForDraggedTypes([.fileURL])
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        if let fill = fillColorProvider?() {
            layer?.backgroundColor = fill.cgColor
        }
    }

    func refreshTheme() {
        needsDisplay = true
        updateLayer()
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        return .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let items = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              !items.isEmpty else {
            return false
        }
        onDropURLs?(items)
        return true
    }
}

// MARK: - Native Apple ImageIO Helpers (Zero Dependencies)

enum OllaImageIO {
    static func loadBundledLogo(maxPixelSize: Int = 128) -> NSImage? {
        if let url = Bundle.main.url(forResource: "favicon", withExtension: "png"),
           let img = loadThumbnail(url: url, maxPixelSize: maxPixelSize) {
            return img
        }
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let img = loadThumbnail(url: url, maxPixelSize: maxPixelSize) {
            return img
        }
        return NSImage(systemSymbolName: "cpu.fill", accessibilityDescription: "LocalAIOlla")
    }

    static func loadThumbnail(url: URL, maxPixelSize: Int = 256) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    static func encodeImageToBase64JPEG(url: URL, maxPixelSize: Int = 1280) -> String? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let jpegData = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.82]) else {
            return nil
        }
        return jpegData.base64EncodedString()
    }
}
