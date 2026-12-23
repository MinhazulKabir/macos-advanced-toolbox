import AppKit
import Foundation
import ImageIO

// MARK: - Constants & OS Presets

enum MVBConstants {
    static let appName = "MacVBox"
    static let appDisplayName = "MacVBox VM Manager"
    static let appVersion = "2.0.0"
    static let bundleID = "com.macvbox.vmmanager"
    static let ipcActivateNotification = Notification.Name("com.macvbox.vmmanager.activate")

    static let defaultVMFolder: String = {
        (NSHomeDirectory() as NSString).appendingPathComponent("MacVBox VMs")
    }()

    static let validArchitectures = ["aarch64", "x86_64"]
    static let validDiskFormats = ["qcow2", "vdi", "vmdk", "raw"]
    static let validDiskBuses = ["virtio", "sata", "nvme", "ide"]
    static let validNetworkModes = [
        "NAT",
        "Shared (vmnet-shared)",
        "Bridged (vmnet-bridged)",
        "Host-Only (vmnet-host)",
        "Not Attached"
    ]
    static let validNICModels = ["virtio-net-pci", "e1000", "e1000e", "rtl8139"]
    static let validDisplayControllers = ["virtio-gpu", "ramfb", "std-vga", "qxl"]
    static let validAccelerators = ["auto", "hvf", "tcg"]
    static let validVMStates = ["Powered Off", "Running", "Paused", "Saved", "Aborted"]
    static let osFamilies = ["Linux", "Microsoft Windows", "BSD", "macOS", "Other"]

    static let qemuSearchDirs = [
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/usr/bin",
        "/opt/local/bin"
    ]

    static let uefiSearchDirs = [
        "/opt/homebrew/share/qemu",
        "/usr/local/share/qemu",
        "/usr/share/qemu",
        "/usr/share/OVMF",
        "/usr/share/AAVMF"
    ]

    struct OSPreset {
        let version: String
        let arch: String
        let ramMB: Int
        let cpus: Int
        let diskGB: Double
        let uefi: Bool
        let display: String
        let nic: String
        let bus: String
    }

    static let osPresets: [String: [OSPreset]] = [
        "Linux": [
            OSPreset(version: "Ubuntu (ARM64 / Apple Silicon)", arch: "aarch64", ramMB: 2048, cpus: 2, diskGB: 25, uefi: true, display: "virtio-gpu", nic: "virtio-net-pci", bus: "virtio"),
            OSPreset(version: "Ubuntu (64-bit x86_64)", arch: "x86_64", ramMB: 2048, cpus: 2, diskGB: 25, uefi: true, display: "virtio-gpu", nic: "virtio-net-pci", bus: "virtio"),
            OSPreset(version: "Debian (ARM64)", arch: "aarch64", ramMB: 2048, cpus: 2, diskGB: 20, uefi: true, display: "virtio-gpu", nic: "virtio-net-pci", bus: "virtio"),
            OSPreset(version: "Fedora Workstation (ARM64)", arch: "aarch64", ramMB: 3072, cpus: 2, diskGB: 30, uefi: true, display: "virtio-gpu", nic: "virtio-net-pci", bus: "virtio"),
            OSPreset(version: "Kali Linux (ARM64)", arch: "aarch64", ramMB: 2048, cpus: 2, diskGB: 30, uefi: true, display: "virtio-gpu", nic: "virtio-net-pci", bus: "virtio"),
            OSPreset(version: "Arch Linux (64-bit x86_64)", arch: "x86_64", ramMB: 2048, cpus: 2, diskGB: 20, uefi: true, display: "virtio-gpu", nic: "virtio-net-pci", bus: "virtio"),
            OSPreset(version: "Other Linux (64-bit)", arch: "aarch64", ramMB: 1024, cpus: 2, diskGB: 16, uefi: true, display: "virtio-gpu", nic: "virtio-net-pci", bus: "virtio")
        ],
        "Microsoft Windows": [
            OSPreset(version: "Windows 11 (ARM64)", arch: "aarch64", ramMB: 4096, cpus: 4, diskGB: 48, uefi: true, display: "ramfb", nic: "virtio-net-pci", bus: "virtio"),
            OSPreset(version: "Windows 11 (64-bit x86_64)", arch: "x86_64", ramMB: 4096, cpus: 4, diskGB: 50, uefi: true, display: "std-vga", nic: "e1000e", bus: "sata"),
            OSPreset(version: "Windows 10 (64-bit x86_64)", arch: "x86_64", ramMB: 3072, cpus: 2, diskGB: 40, uefi: true, display: "std-vga", nic: "e1000", bus: "sata")
        ],
        "BSD": [
            OSPreset(version: "FreeBSD (ARM64)", arch: "aarch64", ramMB: 1024, cpus: 2, diskGB: 20, uefi: true, display: "virtio-gpu", nic: "virtio-net-pci", bus: "virtio"),
            OSPreset(version: "FreeBSD (64-bit x86_64)", arch: "x86_64", ramMB: 1024, cpus: 2, diskGB: 20, uefi: false, display: "std-vga", nic: "e1000", bus: "sata"),
            OSPreset(version: "OpenBSD (ARM64)", arch: "aarch64", ramMB: 1024, cpus: 2, diskGB: 16, uefi: true, display: "ramfb", nic: "virtio-net-pci", bus: "virtio")
        ],
        "macOS": [
            OSPreset(version: "macOS (64-bit x86_64 / Experimental)", arch: "x86_64", ramMB: 4096, cpus: 4, diskGB: 60, uefi: true, display: "std-vga", nic: "e1000e", bus: "sata")
        ],
        "Other": [
            OSPreset(version: "Other / Unknown (ARM64)", arch: "aarch64", ramMB: 1024, cpus: 2, diskGB: 16, uefi: true, display: "ramfb", nic: "virtio-net-pci", bus: "virtio"),
            OSPreset(version: "Other / Unknown (x86_64)", arch: "x86_64", ramMB: 1024, cpus: 2, diskGB: 16, uefi: false, display: "std-vga", nic: "e1000", bus: "ide")
        ]
    ]

    static func generateMACAddress() -> String {
        let b3 = UInt8.random(in: 0...255)
        let b4 = UInt8.random(in: 0...255)
        let b5 = UInt8.random(in: 0...255)
        return String(format: "52:54:00:%02X:%02X:%02X", b3, b4, b5)
    }

    static func utcNowString() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss 'UTC'"
        f.timeZone = TimeZone(secondsFromGMT: 0)
        return f.string(from: Date())
    }

    static func osIconName(for family: String) -> String {
        switch family {
        case "Linux": return "os_linux"
        case "Microsoft Windows": return "os_windows"
        case "BSD": return "os_bsd"
        case "macOS": return "os_macos"
        default: return "os_other"
        }
    }

    static func hostArch() -> String {
        #if arch(arm64)
        return "aarch64"
        #else
        return "x86_64"
        #endif
    }

    static func hostRAMMB() -> Int {
        Int(ProcessInfo.processInfo.physicalMemory / (1024 * 1024))
    }

    static func hostCPUCount() -> Int {
        max(1, ProcessInfo.processInfo.processorCount)
    }

    static func hostFreeDiskGB() -> Int {
        if let attrs = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()),
           let free = attrs[.systemFreeSize] as? NSNumber {
            return Int(free.uint64Value / (1024 * 1024 * 1024))
        }
        return 0
    }
}

// MARK: - Data Models

struct PortForwardRule: Codable, Equatable {
    var name: String
    var protocolType: String // "tcp" or "udp"
    var hostIP: String
    var hostPort: Int
    var guestPort: Int

    init(name: String = "SSH", protocolType: String = "tcp", hostIP: String = "127.0.0.1", hostPort: Int = 2222, guestPort: Int = 22) {
        self.name = name
        self.protocolType = protocolType.lowercased() == "udp" ? "udp" : "tcp"
        self.hostIP = hostIP.isEmpty ? "127.0.0.1" : hostIP
        self.hostPort = max(1, min(65535, hostPort))
        self.guestPort = max(1, min(65535, guestPort))
    }
}

struct NetworkAdapter: Codable, Equatable {
    var enabled: Bool
    var mode: String
    var model: String
    var macAddress: String
    var bridgeInterface: String
    var portForwards: [PortForwardRule]

    init(
        enabled: Bool = true,
        mode: String = "NAT",
        model: String = "virtio-net-pci",
        macAddress: String = MVBConstants.generateMACAddress(),
        bridgeInterface: String = "en0",
        portForwards: [PortForwardRule] = []
    ) {
        self.enabled = enabled
        self.mode = MVBConstants.validNetworkModes.contains(mode) ? mode : "NAT"
        self.model = MVBConstants.validNICModels.contains(model) ? model : "virtio-net-pci"
        self.macAddress = macAddress.isEmpty ? MVBConstants.generateMACAddress() : macAddress
        self.bridgeInterface = bridgeInterface.isEmpty ? "en0" : bridgeInterface
        self.portForwards = portForwards
    }
}

struct SharedFolder: Codable, Equatable {
    var name: String
    var hostPath: String
    var readOnly: Bool
    var autoMount: Bool

    init(name: String, hostPath: String, readOnly: Bool = false, autoMount: Bool = true) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "[^A-Za-z0-9_\\-]", with: "_", options: .regularExpression)
        self.name = clean.isEmpty ? "shared" : clean
        self.hostPath = hostPath
        self.readOnly = readOnly
        self.autoMount = autoMount
    }
}

struct StorageAttachment: Codable, Equatable {
    var path: String
    var mediaType: String // "disk" or "cdrom"
    var bus: String
    var diskFormat: String
    var readOnly: Bool

    init(path: String, mediaType: String = "disk", bus: String = "virtio", diskFormat: String = "qcow2", readOnly: Bool = false) {
        self.path = path
        self.mediaType = mediaType == "cdrom" ? "cdrom" : "disk"
        self.bus = MVBConstants.validDiskBuses.contains(bus) ? bus : "virtio"
        self.diskFormat = MVBConstants.validDiskFormats.contains(diskFormat) ? diskFormat : "qcow2"
        self.readOnly = readOnly
    }
}

struct VMConfig: Codable {
    var id: String
    var name: String
    var osFamily: String
    var osVersion: String
    var architecture: String
    var vmFolder: String
    var description: String
    var state: String

    // System
    var ramMB: Int
    var cpus: Int
    var accelerator: String
    var uefiEnabled: Bool
    var bootOrder: String
    var chipset: String

    // Display
    var vramMB: Int
    var displayController: String
    var hiDPIRetina: Bool
    var vncPort: Int

    // Storage
    var disks: [StorageAttachment]
    var isoPath: String

    // Audio
    var audioEnabled: Bool
    var audioDriver: String

    // Network
    var networkAdapters: [NetworkAdapter]

    // USB & Serial
    var usbEnabled: Bool
    var usbController: String
    var serialEnabled: Bool

    // Shared Folders
    var sharedFolders: [SharedFolder]

    // Extra QEMU Args
    var extraArgs: String

    // Timestamps
    var createdAt: String
    var updatedAt: String

    init(
        id: String = UUID().uuidString,
        name: String = "New Virtual Machine",
        osFamily: String = "Linux",
        osVersion: String = "Ubuntu (ARM64 / Apple Silicon)",
        architecture: String = "aarch64",
        vmFolder: String = MVBConstants.defaultVMFolder,
        description: String = "",
        state: String = "Powered Off",
        ramMB: Int = 2048,
        cpus: Int = 2,
        accelerator: String = "auto",
        uefiEnabled: Bool = true,
        bootOrder: String = "dc",
        chipset: String = "auto",
        vramMB: Int = 128,
        displayController: String = "virtio-gpu",
        hiDPIRetina: Bool = true,
        vncPort: Int = 5900,
        disks: [StorageAttachment] = [],
        isoPath: String = "",
        audioEnabled: Bool = true,
        audioDriver: String = "coreaudio",
        networkAdapters: [NetworkAdapter] = [NetworkAdapter()],
        usbEnabled: Bool = true,
        usbController: String = "qemu-xhci",
        serialEnabled: Bool = true,
        sharedFolders: [SharedFolder] = [],
        extraArgs: String = "",
        createdAt: String = MVBConstants.utcNowString(),
        updatedAt: String = MVBConstants.utcNowString()
    ) {
        self.id = id
        self.name = name
        self.osFamily = osFamily
        self.osVersion = osVersion
        self.architecture = architecture
        self.vmFolder = vmFolder
        self.description = description
        self.state = state
        self.ramMB = ramMB
        self.cpus = cpus
        self.accelerator = accelerator
        self.uefiEnabled = uefiEnabled
        self.bootOrder = bootOrder
        self.chipset = chipset
        self.vramMB = vramMB
        self.displayController = displayController
        self.hiDPIRetina = hiDPIRetina
        self.vncPort = vncPort
        self.disks = disks
        self.isoPath = isoPath
        self.audioEnabled = audioEnabled
        self.audioDriver = audioDriver
        self.networkAdapters = networkAdapters.isEmpty ? [NetworkAdapter()] : Array(networkAdapters.prefix(4))
        self.usbEnabled = usbEnabled
        self.usbController = usbController
        self.serialEnabled = serialEnabled
        self.sharedFolders = sharedFolders
        self.extraArgs = extraArgs
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var primaryDisk: StorageAttachment? {
        disks.first { $0.mediaType == "disk" && !$0.path.isEmpty }
    }

    mutating func validated() throws {
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty || name == "." || name == ".." || name.contains("/") || name.contains("\\") {
            throw NSError(domain: "MacVBox", code: 1, userInfo: [NSLocalizedDescriptionKey: "VM name must be a valid single folder name."])
        }
        if !MVBConstants.validArchitectures.contains(architecture) {
            architecture = "aarch64"
        }
        if !MVBConstants.validVMStates.contains(state) {
            state = "Powered Off"
        }
        ramMB = max(256, min(65536, ramMB))
        cpus = max(1, min(32, cpus))
        vramMB = max(16, min(1024, vramMB))
        vncPort = max(5900, min(65500, vncPort))
        if !MVBConstants.validAccelerators.contains(accelerator) { accelerator = "auto" }
        if !MVBConstants.validDisplayControllers.contains(displayController) { displayController = "virtio-gpu" }
        if networkAdapters.isEmpty { networkAdapters = [NetworkAdapter()] }
        updatedAt = MVBConstants.utcNowString()
    }
}

struct SnapshotRecord: Codable {
    var id: String
    var vmID: String
    var name: String
    var description: String
    var diskPath: String
    var createdAt: String

    init(id: String = UUID().uuidString, vmID: String, name: String, description: String = "", diskPath: String, createdAt: String = MVBConstants.utcNowString()) {
        self.id = id
        self.vmID = vmID
        self.name = name
        self.description = description
        self.diskPath = diskPath
        self.createdAt = createdAt
    }
}

struct VirtualDiskRecord: Codable {
    var id: String
    var name: String
    var path: String
    var diskFormat: String
    var sizeGB: Double
    var mediaType: String // "disk" or "cdrom"
    var createdAt: String

    init(id: String = UUID().uuidString, name: String, path: String, diskFormat: String = "qcow2", sizeGB: Double = 20.0, mediaType: String = "disk", createdAt: String = MVBConstants.utcNowString()) {
        self.id = id
        self.name = name
        self.path = path
        self.diskFormat = diskFormat
        self.sizeGB = sizeGB
        self.mediaType = mediaType
        self.createdAt = createdAt
    }
}

struct VMLogEntry: Codable {
    var timestamp: String
    var vmID: String
    var level: String
    var message: String
}

struct AppSettings: Codable {
    var darkMode: Bool
    var defaultVMFolder: String
    var qemuAarch64Path: String
    var qemuX86Path: String
    var qemuImgPath: String

    static func defaults() -> AppSettings {
        AppSettings(
            darkMode: true,
            defaultVMFolder: MVBConstants.defaultVMFolder,
            qemuAarch64Path: "",
            qemuX86Path: "",
            qemuImgPath: ""
        )
    }
}

struct HostCapabilities {
    let osName: String
    let hostArch: String
    let ramMB: Int
    let cpuCount: Int
    let qemuAarch64: String?
    let qemuX86: String?
    let qemuImg: String?
    let uefiAarch64Code: String?
    let uefiAarch64Vars: String?
    let uefiX86Code: String?
    let hvfSupported: Bool
}

struct MVBPersistedState: Codable {
    var settings: AppSettings
    var vms: [VMConfig]
    var snapshots: [SnapshotRecord]
    var media: [VirtualDiskRecord]
    var logs: [VMLogEntry]
}

// MARK: - Crisp WCAG AAA High-Contrast Dark & Light Palette

enum MVBTheme {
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

    static var codeBg: NSColor {
        isDark ? NSColor(calibratedRed: 0.039, green: 0.055, blue: 0.086, alpha: 1.0)
               : NSColor(calibratedRed: 0.922, green: 0.941, blue: 0.969, alpha: 1.0)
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

    static func stateColor(_ state: String) -> NSColor {
        switch state {
        case "Running": return success
        case "Paused": return warning
        case "Aborted": return danger
        default: return textSecondary
        }
    }
}

// MARK: - Native Apple ImageIO Icon Loader

enum MVBImageIO {
    private static var cache: [String: NSImage] = [:]

    static func loadIcon(named name: String, maxPixelSize: Int = 64) -> NSImage? {
        let themeDir = MVBTheme.isDark ? "dark" : "light"
        let key = "\(themeDir)/\(name)_\(maxPixelSize)"
        if let cached = cache[key] { return cached }

        guard let resURL = Bundle.main.resourceURL else { return nil }
        let candidates = [
            resURL.appendingPathComponent("icons/\(themeDir)/\(name).png"),
            resURL.appendingPathComponent("icons/\(name).png"),
            resURL.appendingPathComponent("\(name).icns")
        ]
        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            if let img = decodeThumbnail(url: url, maxPixelSize: maxPixelSize) {
                cache[key] = img
                return img
            }
        }
        return nil
    }

    static func loadAppIcon(maxPixelSize: Int = 128) -> NSImage? {
        if let img = loadIcon(named: "app_icon", maxPixelSize: maxPixelSize) {
            return img
        }
        if let url = Bundle.main.url(forResource: "MacVBox", withExtension: "icns") {
            return decodeThumbnail(url: url, maxPixelSize: maxPixelSize)
        }
        return NSImage(systemSymbolName: "desktopcomputer", accessibilityDescription: "MacVBox")
    }

    static func loadBanner(isDark: Bool, maxPixelSize: Int = 1800) -> NSImage? {
        let name = isDark ? "hero_dark" : "hero_light"
        let key = "banner_\(name)_\(maxPixelSize)"
        if let cached = cache[key] { return cached }
        guard let resURL = Bundle.main.resourceURL else { return nil }
        let url = resURL.appendingPathComponent("banners/\(name).png")
        if FileManager.default.fileExists(atPath: url.path),
           let img = decodeThumbnail(url: url, maxPixelSize: maxPixelSize) {
            cache[key] = img
            return img
        }
        return nil
    }

    static func decodeThumbnail(url: URL, maxPixelSize: Int) -> NSImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}
