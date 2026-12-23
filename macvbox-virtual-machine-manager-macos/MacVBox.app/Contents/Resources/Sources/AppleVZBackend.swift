import AppKit
import Foundation
import Virtualization

// MARK: - Native Apple Sparse Disk & APFS Snapshot Manager (Zero External Tools)

enum MVBNativeDiskManager {
    static func createSparseDisk(at path: String, sizeGB: Double) throws {
        let parent = (path as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: path) {
            try FileManager.default.removeItem(atPath: path)
        }
        FileManager.default.createFile(atPath: path, contents: nil)
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        defer { try? handle.close() }
        let bytes = max(UInt64(512 * 1024 * 1024), UInt64(sizeGB * 1024.0 * 1024.0 * 1024.0))
        try handle.truncate(atOffset: bytes)
    }

    static func resizeSparseDisk(at path: String, sizeSpec: String) throws {
        let spec = sizeSpec.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !spec.isEmpty else {
            throw NSError(domain: "MacVBox", code: 301, userInfo: [NSLocalizedDescriptionKey: "Enter a target or delta size (e.g. +10G or 40G)."])
        }
        let attrs = try FileManager.default.attributesOfItem(atPath: path)
        let currentBytes = (attrs[.size] as? NSNumber)?.uint64Value ?? 0

        let isDelta = spec.hasPrefix("+")
        let cleanNumStr = spec
            .replacingOccurrences(of: "+", with: "")
            .replacingOccurrences(of: "GB", with: "")
            .replacingOccurrences(of: "G", with: "")
            .replacingOccurrences(of: "MB", with: "")
            .replacingOccurrences(of: "M", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard let numVal = Double(cleanNumStr), numVal > 0 else {
            throw NSError(domain: "MacVBox", code: 302, userInfo: [NSLocalizedDescriptionKey: "Invalid size format. Use e.g. +10G or 40G."])
        }
        let unitMultiplier: Double = spec.contains("M") ? (1024.0 * 1024.0) : (1024.0 * 1024.0 * 1024.0)
        let deltaOrTarget = UInt64(numVal * unitMultiplier)
        let newBytes = isDelta ? (currentBytes + deltaOrTarget) : max(currentBytes, deltaOrTarget)

        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        defer { try? handle.close() }
        try handle.truncate(atOffset: newBytes)
    }

    static func inspectDisk(at path: String) throws -> String {
        let attrs = try FileManager.default.attributesOfItem(atPath: path)
        let sizeBytes = (attrs[.size] as? NSNumber)?.uint64Value ?? 0
        let sizeGB = Double(sizeBytes) / (1024.0 * 1024.0 * 1024.0)
        let ext = (path as NSString).pathExtension.lowercased()
        let modified = (attrs[.modificationDate] as? Date)?.description ?? "Unknown"
        return """
        File: \((path as NSString).lastPathComponent)
        Path: \(path)
        Format: \(ext.isEmpty ? "raw" : ext) (Apple Native Virtualization Sparse Disk)
        Virtual Size: \(String(format: "%.2f GB", sizeGB)) (\(sizeBytes) bytes)
        Modified: \(modified)
        """
    }

    static func snapshotStoragePath(vm: VMConfig, snapshotID: String) -> String {
        let vmDir = (vm.vmFolder as NSString).appendingPathComponent(vm.name)
        let snapDir = (vmDir as NSString).appendingPathComponent("Snapshots")
        try? FileManager.default.createDirectory(atPath: snapDir, withIntermediateDirectories: true)
        return (snapDir as NSString).appendingPathComponent("snap-\(snapshotID).img")
    }

    static func createAPFSSnapshot(diskPath: String, destinationPath: String) throws {
        if FileManager.default.fileExists(atPath: destinationPath) {
            try FileManager.default.removeItem(atPath: destinationPath)
        }
        try FileManager.default.copyItem(atPath: diskPath, toPath: destinationPath)
    }

    static func restoreAPFSSnapshot(snapshotPath: String, targetDiskPath: String) throws {
        guard FileManager.default.fileExists(atPath: snapshotPath) else {
            throw NSError(domain: "MacVBox", code: 305, userInfo: [NSLocalizedDescriptionKey: "Snapshot file not found on disk."])
        }
        if FileManager.default.fileExists(atPath: targetDiskPath) {
            try FileManager.default.removeItem(atPath: targetDiskPath)
        }
        try FileManager.default.copyItem(atPath: snapshotPath, toPath: targetDiskPath)
    }
}

// MARK: - Live Apple Virtualization.framework Display Window

final class MVBVMDisplayWindowController: NSWindowController {
    let vmID: String
    let vmView = VZVirtualMachineView()
    var onWindowClosed: ((String) -> Void)?

    init(vmID: String, title: String, virtualMachine: VZVirtualMachine) {
        self.vmID = vmID
        let sf = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let dw = min(960, max(720, sf.width - 100))
        let dh = min(620, max(480, sf.height - 100))
        let rect = NSRect(x: 0, y: 0, width: dw, height: dh)
        let win = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = "\(title) — MacVBox Native VM Display"
        win.isReleasedWhenClosed = false
        win.center()

        super.init(window: win)
        vmView.virtualMachine = virtualMachine
        vmView.capturesSystemKeys = true
        vmView.automaticallyReconfiguresDisplay = true
        win.contentView = vmView
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

// MARK: - Native Apple Virtualization.framework Runner

final class MVBAppleVZSession: NSObject, VZVirtualMachineDelegate {
    let vmID: String
    let virtualMachine: VZVirtualMachine
    var displayController: MVBVMDisplayWindowController?
    var onStateChange: ((String, String, String?) -> Void)?

    init(vm: VMConfig, headless: Bool) throws {
        let hostArch = MVBConstants.hostArch()
        guard vm.architecture == hostArch else {
            throw NSError(
                domain: "MacVBox.VZ",
                code: 400,
                userInfo: [NSLocalizedDescriptionKey: "Apple Native Virtualization runs \(hostArch) guests directly without QEMU. Set this VM's Architecture to '\(hostArch)' in Settings."]
            )
        }

        let config = VZVirtualMachineConfiguration()
        config.cpuCount = max(
            VZVirtualMachineConfiguration.minimumAllowedCPUCount,
            min(vm.cpus, VZVirtualMachineConfiguration.maximumAllowedCPUCount)
        )
        let requestedBytes = UInt64(vm.ramMB) * 1024 * 1024
        config.memorySize = max(
            VZVirtualMachineConfiguration.minimumAllowedMemorySize,
            min(requestedBytes, VZVirtualMachineConfiguration.maximumAllowedMemorySize)
        )

        config.platform = VZGenericPlatformConfiguration()

        // Per-VM UEFI NVRAM store
        let vmDir = (vm.vmFolder as NSString).appendingPathComponent(vm.name)
        try FileManager.default.createDirectory(atPath: vmDir, withIntermediateDirectories: true)
        let nvramURL = URL(fileURLWithPath: (vmDir as NSString).appendingPathComponent("nvram-\(vm.id.prefix(8)).bin"))
        let bootLoader = VZEFIBootLoader()
        if FileManager.default.fileExists(atPath: nvramURL.path) {
            bootLoader.variableStore = VZEFIVariableStore(url: nvramURL)
        } else {
            bootLoader.variableStore = try VZEFIVariableStore(creatingVariableStoreAt: nvramURL, options: .allowOverwrite)
        }
        config.bootLoader = bootLoader

        // Graphics
        let gpu = VZVirtioGraphicsDeviceConfiguration()
        gpu.scanouts = [VZVirtioGraphicsScanoutConfiguration(widthInPixels: 1440, heightInPixels: 900)]
        config.graphicsDevices = [gpu]

        // Keyboard & Mouse
        config.keyboards = [VZUSBKeyboardConfiguration()]
        config.pointingDevices = [VZUSBScreenCoordinatePointingDeviceConfiguration()]

        // Storage (ISO + Virtual Disks)
        var storageDevs: [VZStorageDeviceConfiguration] = []
        let isoTrimmed = vm.isoPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !isoTrimmed.isEmpty && FileManager.default.fileExists(atPath: isoTrimmed) {
            let isoAtt = try VZDiskImageStorageDeviceAttachment(url: URL(fileURLWithPath: isoTrimmed), readOnly: true)
            storageDevs.append(VZUSBMassStorageDeviceConfiguration(attachment: isoAtt))
        }
        for disk in vm.disks where !disk.path.isEmpty && FileManager.default.fileExists(atPath: disk.path) {
            let att = try VZDiskImageStorageDeviceAttachment(url: URL(fileURLWithPath: disk.path), readOnly: disk.readOnly)
            storageDevs.append(VZVirtioBlockDeviceConfiguration(attachment: att))
        }
        config.storageDevices = storageDevs

        // Network (Native Apple NAT)
        var netDevs: [VZNetworkDeviceConfiguration] = []
        for nic in vm.networkAdapters where nic.enabled && nic.mode != "Not Attached" {
            let dev = VZVirtioNetworkDeviceConfiguration()
            dev.attachment = VZNATNetworkDeviceAttachment()
            if let mac = VZMACAddress(string: nic.macAddress) {
                dev.macAddress = mac
            }
            netDevs.append(dev)
        }
        config.networkDevices = netDevs

        // Audio (Native CoreAudio)
        if vm.audioEnabled {
            let sound = VZVirtioSoundDeviceConfiguration()
            let outStream = VZVirtioSoundDeviceOutputStreamConfiguration()
            outStream.sink = VZHostAudioOutputStreamSink()
            let inStream = VZVirtioSoundDeviceInputStreamConfiguration()
            inStream.source = VZHostAudioInputStreamSource()
            sound.streams = [outStream, inStream]
            config.audioDevices = [sound]
        }

        // Shared Folders (Native VirtioFS)
        var fsDevs: [VZDirectorySharingDeviceConfiguration] = []
        for sf in vm.sharedFolders where FileManager.default.fileExists(atPath: sf.hostPath) {
            let shared = VZSharedDirectory(url: URL(fileURLWithPath: sf.hostPath), readOnly: sf.readOnly)
            let share = VZSingleDirectoryShare(directory: shared)
            let dev = VZVirtioFileSystemDeviceConfiguration(tag: sf.name)
            dev.share = share
            fsDevs.append(dev)
        }
        config.directorySharingDevices = fsDevs

        // Entropy & Balloon
        config.entropyDevices = [VZVirtioEntropyDeviceConfiguration()]
        config.memoryBalloonDevices = [VZVirtioTraditionalMemoryBalloonDeviceConfiguration()]

        try config.validate()

        self.vmID = vm.id
        self.virtualMachine = VZVirtualMachine(configuration: config, queue: .main)
        super.init()
        self.virtualMachine.delegate = self

        if !headless {
            let disp = MVBVMDisplayWindowController(vmID: vm.id, title: vm.name, virtualMachine: virtualMachine)
            self.displayController = disp
        }
    }

    func start(completion: @escaping (Result<Void, Error>) -> Void) {
        virtualMachine.start { [weak self] result in
            switch result {
            case .success:
                self?.displayController?.showWindow(nil)
                self?.displayController?.window?.makeKeyAndOrderFront(nil)
                completion(.success(()))
            case .failure(let err):
                self?.displayController?.close()
                completion(.failure(err))
            }
        }
    }

    func pause(completion: @escaping (Result<Void, Error>) -> Void) {
        virtualMachine.pause { result in
            completion(result)
        }
    }

    func resume(completion: @escaping (Result<Void, Error>) -> Void) {
        virtualMachine.resume { result in
            completion(result)
        }
    }

    func acpiShutdown() throws {
        try virtualMachine.requestStop()
    }

    func forceStop(completion: @escaping (Error?) -> Void) {
        virtualMachine.stop { [weak self] err in
            self?.displayController?.close()
            completion(err)
        }
    }

    // MARK: - VZVirtualMachineDelegate

    func guestDidStop(_ virtualMachine: VZVirtualMachine) {
        displayController?.close()
        onStateChange?(vmID, "Powered Off", "Guest OS shut down cleanly.")
    }

    func virtualMachine(_ virtualMachine: VZVirtualMachine, didStopWithError error: Error) {
        displayController?.close()
        onStateChange?(vmID, "Aborted", "VM stopped with error: \(error.localizedDescription)")
    }
}
