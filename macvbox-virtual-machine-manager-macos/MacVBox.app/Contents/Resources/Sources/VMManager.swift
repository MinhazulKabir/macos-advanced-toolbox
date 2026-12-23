import Foundation

final class MVBVMManager {
    let storage: MVBStorage
    private(set) var caps: HostCapabilities
    private var vzSessions: [String: MVBAppleVZSession] = [:]
    private var runningProcesses: [String: Process] = [:]
    private var qmpSockets: [String: String] = [:]
    private var serialLogPaths: [String: String] = [:]
    private var runtimeLogPaths: [String: String] = [:]

    var onAsyncStateChange: (() -> Void)?

    init(storage: MVBStorage = MVBStorage()) {
        self.storage = storage
        self.caps = MVBQEMUBackend.detectHostCapabilities(settings: storage.getSettings())
        for vm in storage.listVMs() where vm.state == "Running" || vm.state == "Paused" {
            storage.updateVMState(id: vm.id, state: "Powered Off")
        }
    }

    func refreshCapabilities() -> HostCapabilities {
        caps = MVBQEMUBackend.detectHostCapabilities(settings: storage.getSettings())
        return caps
    }

    // MARK: - VM CRUD

    func listVMs(search: String = "") -> [VMConfig] {
        storage.listVMs(search: search)
    }

    func getVM(id: String) -> VMConfig? {
        storage.getVM(id: id)
    }

    func createVM(
        config: VMConfig,
        diskMode: String,
        newDiskSizeGB: Double = 25.0,
        newDiskFormat: String = "raw",
        newDiskBus: String = "virtio",
        existingDiskPath: String = ""
    ) throws -> VMConfig {
        var vm = config
        try vm.validated()

        let vmDir = (vm.vmFolder as NSString).appendingPathComponent(vm.name)
        try FileManager.default.createDirectory(atPath: vmDir, withIntermediateDirectories: true)

        if diskMode == "create" {
            let safeName = vm.name.replacingOccurrences(of: " ", with: "_")
            let useNativeRaw = (newDiskFormat == "raw" || caps.qemuImg == nil)
            let actualFmt = useNativeRaw ? "raw" : newDiskFormat
            let ext = useNativeRaw ? "img" : actualFmt
            let diskPath = (vmDir as NSString).appendingPathComponent("\(safeName).\(ext)")

            if useNativeRaw {
                try MVBNativeDiskManager.createSparseDisk(at: diskPath, sizeGB: newDiskSizeGB)
            } else {
                try MVBDiskManager.createDisk(qemuImgPath: caps.qemuImg, path: diskPath, sizeGB: newDiskSizeGB, format: actualFmt)
            }

            vm.disks = [StorageAttachment(path: diskPath, mediaType: "disk", bus: newDiskBus, diskFormat: actualFmt)]
            storage.registerMedia(VirtualDiskRecord(
                name: (diskPath as NSString).lastPathComponent,
                path: diskPath,
                diskFormat: actualFmt,
                sizeGB: newDiskSizeGB,
                mediaType: "disk"
            ))
        } else if diskMode == "existing" && !existingDiskPath.isEmpty {
            let ext = (existingDiskPath as NSString).pathExtension.lowercased()
            let fmt = MVBConstants.validDiskFormats.contains(ext) ? ext : "raw"
            vm.disks = [StorageAttachment(path: existingDiskPath, mediaType: "disk", bus: newDiskBus, diskFormat: fmt)]
        }

        if !vm.isoPath.isEmpty {
            storage.registerMedia(VirtualDiskRecord(
                name: (vm.isoPath as NSString).lastPathComponent,
                path: vm.isoPath,
                diskFormat: "raw",
                sizeGB: 0,
                mediaType: "cdrom"
            ))
        }

        storage.saveVM(vm)
        storage.addLog(vmID: vm.id, level: "INFO", message: "Created VM '\(vm.name)' (\(vm.osVersion), \(vm.architecture), \(vm.ramMB) MB RAM, \(vm.cpus) vCPUs).")
        return vm
    }

    func updateVM(_ config: VMConfig) throws -> VMConfig {
        var vm = config
        try vm.validated()
        storage.saveVM(vm)
        storage.addLog(vmID: vm.id, level: "INFO", message: "Updated configuration for '\(vm.name)'.")
        return vm
    }

    func deleteVM(id: String, deleteFiles: Bool) throws {
        if vzSessions[id] != nil || (runningProcesses[id]?.isRunning ?? false) {
            try? forcePowerOff(id: id)
        }
        guard let vm = storage.getVM(id: id) else { return }
        if deleteFiles {
            for d in vm.disks where !d.path.isEmpty {
                try? FileManager.default.removeItem(atPath: d.path)
            }
            let vmDir = (vm.vmFolder as NSString).appendingPathComponent(vm.name)
            if FileManager.default.fileExists(atPath: vmDir) {
                try? FileManager.default.removeItem(atPath: vmDir)
            }
        }
        storage.deleteVM(id: id)
    }

    // MARK: - Command Preview & Native Apple Virtualization Execution

    func previewCommand(vm: VMConfig, mode: String = "normal") -> String {
        if vm.architecture == caps.hostArch {
            return "Apple Native Virtualization.framework (VZVirtualMachine • \(vm.architecture) • \(vm.ramMB) MB RAM • \(vm.cpus) vCPUs • UEFI + VirtioGPU + CoreAudio + NAT + VirtioFS — Zero External Dependencies)"
        }
        let qmp = storage.runtimeDir.appendingPathComponent("qmp-\(vm.id.prefix(8)).sock").path
        let serial = storage.runtimeDir.appendingPathComponent("serial-\(vm.id.prefix(8)).log").path
        let args = MVBQEMUBackend.buildQEMUCommand(vm: vm, caps: caps, mode: mode, qmpSocketPath: qmp, serialLogPath: serial)
        return MVBQEMUBackend.formatCommandForDisplay(args)
    }

    func startVM(id: String, mode: String = "normal") throws {
        guard let vm = storage.getVM(id: id) else {
            throw NSError(domain: "MacVBox", code: 200, userInfo: [NSLocalizedDescriptionKey: "VM not found."])
        }
        if vzSessions[id] != nil || (runningProcesses[id]?.isRunning ?? false) {
            throw NSError(domain: "MacVBox", code: 201, userInfo: [NSLocalizedDescriptionKey: "VM '\(vm.name)' is already running."])
        }

        // Primary Zero-Dependency Engine: Apple Native Virtualization.framework
        if vm.architecture == caps.hostArch {
            let session = try MVBAppleVZSession(vm: vm, headless: (mode == "headless"))
            session.onStateChange = { [weak self] changedID, newState, msg in
                guard let self = self else { return }
                self.vzSessions.removeValue(forKey: changedID)
                self.storage.updateVMState(id: changedID, state: newState)
                if let m = msg {
                    self.storage.addLog(vmID: changedID, level: newState == "Aborted" ? "WARN" : "INFO", message: m)
                }
                self.onAsyncStateChange?()
            }
            vzSessions[id] = session
            storage.updateVMState(id: id, state: "Running")
            storage.addLog(vmID: id, level: "INFO", message: "Starting '\(vm.name)' via Apple Native Virtualization.framework (\(mode) mode)...")

            session.start { [weak self] result in
                guard let self = self else { return }
                switch result {
                case .success:
                    self.storage.addLog(vmID: id, level: "INFO", message: "VM '\(vm.name)' is running natively on Apple Virtualization.framework.")
                    self.onAsyncStateChange?()
                case .failure(let err):
                    self.vzSessions.removeValue(forKey: id)
                    self.storage.updateVMState(id: id, state: "Aborted")
                    self.storage.addLog(vmID: id, level: "ERROR", message: "Apple Virtualization start failed: \(err.localizedDescription)")
                    self.onAsyncStateChange?()
                }
            }
            return
        }

        // Optional QEMU fallback for cross-architecture emulation (e.g. x86_64 on Apple Silicon)
        let requiredBin = (vm.architecture == "aarch64") ? caps.qemuAarch64 : caps.qemuX86
        guard let binPath = requiredBin, FileManager.default.isExecutableFile(atPath: binPath) else {
            throw NSError(domain: "MacVBox", code: 202, userInfo: [
                NSLocalizedDescriptionKey: "This VM is set to '\(vm.architecture)' while your Mac is '\(caps.hostArch)'. Change Architecture to '\(caps.hostArch)' in Settings to run natively with Apple Virtualization (zero dependencies), or install optional QEMU for cross-architecture emulation."
            ])
        }

        let shortID = String(vm.id.prefix(8))
        let qmpPath = storage.runtimeDir.appendingPathComponent("qmp-\(shortID).sock").path
        let serialPath = storage.runtimeDir.appendingPathComponent("serial-\(shortID).log").path
        let runtimeLogPath = storage.runtimeDir.appendingPathComponent("qemu-\(shortID).log").path
        try? FileManager.default.removeItem(atPath: qmpPath)
        FileManager.default.createFile(atPath: runtimeLogPath, contents: Data())
        if vm.serialEnabled {
            FileManager.default.createFile(atPath: serialPath, contents: Data())
        }

        let fullCmd = MVBQEMUBackend.buildQEMUCommand(
            vm: vm,
            caps: caps,
            mode: mode,
            qmpSocketPath: qmpPath,
            serialLogPath: vm.serialEnabled ? serialPath : nil
        )

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: binPath)
        proc.arguments = Array(fullCmd.dropFirst())
        if let logHandle = FileHandle(forWritingAtPath: runtimeLogPath) {
            proc.standardOutput = logHandle
            proc.standardError = logHandle
        }

        try proc.run()
        runningProcesses[id] = proc
        qmpSockets[id] = qmpPath
        serialLogPaths[id] = serialPath
        runtimeLogPaths[id] = runtimeLogPath

        storage.updateVMState(id: id, state: "Running")
        storage.addLog(vmID: id, level: "INFO", message: "Started VM '\(vm.name)' via optional QEMU in \(mode) mode (PID \(proc.processIdentifier)).")
    }

    func pollRunningVMs() -> Bool {
        var changed = false
        let ids = Array(runningProcesses.keys)
        for id in ids {
            guard let proc = runningProcesses[id] else { continue }
            if !proc.isRunning {
                let code = proc.terminationStatus
                runningProcesses.removeValue(forKey: id)
                if let qmp = qmpSockets.removeValue(forKey: id) {
                    try? FileManager.default.removeItem(atPath: qmp)
                }
                let finalState = (code == 0 || code == 15) ? "Powered Off" : "Aborted"
                storage.updateVMState(id: id, state: finalState)
                storage.addLog(vmID: id, level: code == 0 ? "INFO" : "WARN", message: "VM process exited with status \(code) → \(finalState).")
                changed = true
            }
        }
        return changed
    }

    // MARK: - Lifecycle Controls (Apple VZ + QMP)

    private func socketForVM(_ id: String) throws -> String {
        guard let sock = qmpSockets[id], FileManager.default.fileExists(atPath: sock) else {
            throw NSError(domain: "MacVBox", code: 205, userInfo: [NSLocalizedDescriptionKey: "QMP monitor is only active for optional QEMU sessions."])
        }
        return sock
    }

    func pauseVM(id: String) throws {
        if let vz = vzSessions[id] {
            vz.pause { [weak self] result in
                guard let self = self else { return }
                if case .success = result {
                    self.storage.updateVMState(id: id, state: "Paused")
                    self.storage.addLog(vmID: id, level: "INFO", message: "Paused native Apple VZ virtual machine.")
                    self.onAsyncStateChange?()
                }
            }
            return
        }
        let sock = try socketForVM(id)
        _ = try MVBQMPClient.sendOneShot(socketPath: sock) { client in
            try client.stop()
            return "ok"
        }
        storage.updateVMState(id: id, state: "Paused")
        storage.addLog(vmID: id, level: "INFO", message: "Paused VM execution via QMP.")
    }

    func resumeVM(id: String) throws {
        if let vz = vzSessions[id] {
            vz.resume { [weak self] result in
                guard let self = self else { return }
                if case .success = result {
                    self.storage.updateVMState(id: id, state: "Running")
                    self.storage.addLog(vmID: id, level: "INFO", message: "Resumed native Apple VZ virtual machine.")
                    self.onAsyncStateChange?()
                }
            }
            return
        }
        let sock = try socketForVM(id)
        _ = try MVBQMPClient.sendOneShot(socketPath: sock) { client in
            try client.cont()
            return "ok"
        }
        storage.updateVMState(id: id, state: "Running")
        storage.addLog(vmID: id, level: "INFO", message: "Resumed VM execution via QMP.")
    }

    func acpiShutdown(id: String) throws {
        if let vz = vzSessions[id] {
            try vz.acpiShutdown()
            storage.addLog(vmID: id, level: "INFO", message: "Sent native ACPI shutdown request to guest OS.")
            return
        }
        let sock = try socketForVM(id)
        _ = try MVBQMPClient.sendOneShot(socketPath: sock) { client in
            try client.systemPowerdown()
            return "ok"
        }
        storage.addLog(vmID: id, level: "INFO", message: "Sent ACPI shutdown signal via QMP.")
    }

    func resetVM(id: String) throws {
        if vzSessions[id] != nil {
            try forcePowerOff(id: id)
            try startVM(id: id, mode: "normal")
            storage.addLog(vmID: id, level: "INFO", message: "Restarted native Apple VZ virtual machine.")
            return
        }
        let sock = try socketForVM(id)
        _ = try MVBQMPClient.sendOneShot(socketPath: sock) { client in
            try client.systemReset()
            return "ok"
        }
        storage.addLog(vmID: id, level: "INFO", message: "Sent system reset via QMP.")
    }

    func forcePowerOff(id: String) throws {
        if let vz = vzSessions.removeValue(forKey: id) {
            vz.forceStop { [weak self] _ in
                self?.storage.updateVMState(id: id, state: "Powered Off")
                self?.storage.addLog(vmID: id, level: "WARN", message: "Force powered off native Apple VZ virtual machine.")
                self?.onAsyncStateChange?()
            }
            storage.updateVMState(id: id, state: "Powered Off")
            return
        }
        if let sock = qmpSockets[id], FileManager.default.fileExists(atPath: sock) {
            _ = try? MVBQMPClient.sendOneShot(socketPath: sock) { client in
                try client.quit()
                return "ok"
            }
        }
        if let proc = runningProcesses[id], proc.isRunning {
            proc.terminate()
        }
        runningProcesses.removeValue(forKey: id)
        if let qmp = qmpSockets.removeValue(forKey: id) {
            try? FileManager.default.removeItem(atPath: qmp)
        }
        storage.updateVMState(id: id, state: "Powered Off")
        storage.addLog(vmID: id, level: "WARN", message: "Force powered off VM.")
    }

    func runQMPCommand(id: String, command: String) throws -> String {
        if let vz = vzSessions[id] {
            let st = vz.virtualMachine.state
            return "Apple Native Virtualization Engine active (state=\(st.rawValue)). Use toolbar buttons for Pause, Resume, ACPI Shutdown, and Force Off."
        }
        let sock = try socketForVM(id)
        return try MVBQMPClient.sendOneShot(socketPath: sock) { client in
            try client.humanMonitorCommand(command)
        }
    }

    // MARK: - ISO Quick Actions

    func mountISO(id: String, isoPath: String) throws -> VMConfig {
        guard var vm = storage.getVM(id: id) else {
            throw NSError(domain: "MacVBox", code: 210, userInfo: [NSLocalizedDescriptionKey: "VM not found."])
        }
        vm.isoPath = isoPath
        storage.registerMedia(VirtualDiskRecord(
            name: (isoPath as NSString).lastPathComponent,
            path: isoPath,
            diskFormat: "raw",
            sizeGB: 0,
            mediaType: "cdrom"
        ))
        let updated = try updateVM(vm)
        storage.addLog(vmID: id, level: "INFO", message: "Mounted ISO: \((isoPath as NSString).lastPathComponent)")
        return updated
    }

    func ejectISO(id: String) throws -> VMConfig {
        guard var vm = storage.getVM(id: id) else {
            throw NSError(domain: "MacVBox", code: 211, userInfo: [NSLocalizedDescriptionKey: "VM not found."])
        }
        vm.isoPath = ""
        let updated = try updateVM(vm)
        storage.addLog(vmID: id, level: "INFO", message: "Ejected boot ISO.")
        return updated
    }

    // MARK: - Native APFS Snapshots (Zero External Tools)

    func listSnapshots(vmID: String) -> [SnapshotRecord] {
        storage.listSnapshots(vmID: vmID)
    }

    func takeSnapshot(vmID: String, name: String, description: String) throws -> SnapshotRecord {
        guard let vm = storage.getVM(id: vmID) else {
            throw NSError(domain: "MacVBox", code: 220, userInfo: [NSLocalizedDescriptionKey: "VM not found."])
        }
        if vm.state == "Running" {
            throw NSError(domain: "MacVBox", code: 221, userInfo: [NSLocalizedDescriptionKey: "Power off the VM before taking a snapshot."])
        }
        guard let disk = vm.primaryDisk else {
            throw NSError(domain: "MacVBox", code: 222, userInfo: [NSLocalizedDescriptionKey: "No primary virtual disk attached to this VM."])
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else {
            throw NSError(domain: "MacVBox", code: 224, userInfo: [NSLocalizedDescriptionKey: "Snapshot name cannot be empty."])
        }

        let snapID = UUID().uuidString
        if disk.diskFormat == "qcow2", caps.qemuImg != nil {
            try MVBDiskManager.createSnapshot(qemuImgPath: caps.qemuImg, diskPath: disk.path, name: cleanName)
            let rec = SnapshotRecord(id: snapID, vmID: vmID, name: cleanName, description: description, diskPath: disk.path)
            storage.addSnapshot(rec)
            storage.addLog(vmID: vmID, level: "INFO", message: "Created qcow2 snapshot '\(cleanName)'.")
            return rec
        } else {
            let snapFile = MVBNativeDiskManager.snapshotStoragePath(vm: vm, snapshotID: snapID)
            try MVBNativeDiskManager.createAPFSSnapshot(diskPath: disk.path, destinationPath: snapFile)
            let rec = SnapshotRecord(id: snapID, vmID: vmID, name: cleanName, description: description, diskPath: snapFile)
            storage.addSnapshot(rec)
            storage.addLog(vmID: vmID, level: "INFO", message: "Created instant APFS snapshot '\(cleanName)'.")
            return rec
        }
    }

    func restoreSnapshot(vmID: String, snapshot: SnapshotRecord) throws {
        guard let vm = storage.getVM(id: vmID) else { return }
        if vm.state == "Running" {
            throw NSError(domain: "MacVBox", code: 225, userInfo: [NSLocalizedDescriptionKey: "Power off the VM before restoring a snapshot."])
        }
        if snapshot.diskPath.hasSuffix(".qcow2"), caps.qemuImg != nil {
            try MVBDiskManager.restoreSnapshot(qemuImgPath: caps.qemuImg, diskPath: snapshot.diskPath, name: snapshot.name)
        } else if let primary = vm.primaryDisk {
            try MVBNativeDiskManager.restoreAPFSSnapshot(snapshotPath: snapshot.diskPath, targetDiskPath: primary.path)
        }
        storage.addLog(vmID: vmID, level: "INFO", message: "Restored snapshot '\(snapshot.name)'.")
    }

    func deleteSnapshot(vmID: String, snapshot: SnapshotRecord) throws {
        if snapshot.diskPath.hasSuffix(".qcow2"), caps.qemuImg != nil {
            try? MVBDiskManager.deleteSnapshot(qemuImgPath: caps.qemuImg, diskPath: snapshot.diskPath, name: snapshot.name)
        } else if FileManager.default.fileExists(atPath: snapshot.diskPath) {
            try? FileManager.default.removeItem(atPath: snapshot.diskPath)
        }
        storage.deleteSnapshot(id: snapshot.id)
        storage.addLog(vmID: vmID, level: "INFO", message: "Deleted snapshot '\(snapshot.name)'.")
    }

    // MARK: - Clone VM (Instant Native APFS Copy-on-Write)

    func cloneVM(sourceID: String, newName: String, linkedClone: Bool, regenerateMACs: Bool) throws -> VMConfig {
        guard let src = storage.getVM(id: sourceID) else {
            throw NSError(domain: "MacVBox", code: 230, userInfo: [NSLocalizedDescriptionKey: "Source VM not found."])
        }
        if src.state == "Running" {
            throw NSError(domain: "MacVBox", code: 231, userInfo: [NSLocalizedDescriptionKey: "Power off the source VM before cloning."])
        }

        var clone = src
        clone.id = UUID().uuidString
        clone.name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        clone.state = "Powered Off"
        clone.createdAt = MVBConstants.utcNowString()
        clone.updatedAt = MVBConstants.utcNowString()
        try clone.validated()

        if regenerateMACs {
            clone.networkAdapters = clone.networkAdapters.map { nic in
                var copy = nic
                copy.macAddress = MVBConstants.generateMACAddress()
                return copy
            }
        }

        let cloneDir = (clone.vmFolder as NSString).appendingPathComponent(clone.name)
        try FileManager.default.createDirectory(atPath: cloneDir, withIntermediateDirectories: true)

        var newDisks: [StorageAttachment] = []
        for (idx, disk) in src.disks.enumerated() where !disk.path.isEmpty && FileManager.default.fileExists(atPath: disk.path) {
            let safeName = clone.name.replacingOccurrences(of: " ", with: "_")
            if linkedClone && disk.diskFormat == "qcow2", caps.qemuImg != nil {
                let dstPath = (cloneDir as NSString).appendingPathComponent("\(safeName)_linked_\(idx).qcow2")
                try MVBDiskManager.createLinkedCloneDisk(qemuImgPath: caps.qemuImg, backingPath: disk.path, newPath: dstPath)
                var d = disk
                d.path = dstPath
                newDisks.append(d)
            } else {
                let ext = (disk.path as NSString).pathExtension
                let dstPath = (cloneDir as NSString).appendingPathComponent("\(safeName)_disk_\(idx).\(ext.isEmpty ? "img" : ext)")
                try FileManager.default.copyItem(atPath: disk.path, toPath: dstPath)
                var d = disk
                d.path = dstPath
                newDisks.append(d)
            }
        }
        clone.disks = newDisks
        storage.saveVM(clone)
        storage.addLog(vmID: clone.id, level: "INFO", message: "Cloned from '\(src.name)' (Native APFS Clone).")
        return clone
    }

    // MARK: - Appliance Export / Import

    func exportAppliance(vmID: String, to url: URL) throws {
        guard let vm = storage.getVM(id: vmID) else {
            throw NSError(domain: "MacVBox", code: 240, userInfo: [NSLocalizedDescriptionKey: "VM not found."])
        }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try enc.encode(vm)
        try data.write(to: url, options: .atomic)
        storage.addLog(vmID: vmID, level: "INFO", message: "Exported appliance to \(url.lastPathComponent).")
    }

    func importAppliance(from url: URL) throws -> VMConfig {
        let data = try Data(contentsOf: url)
        var vm = try JSONDecoder().decode(VMConfig.self, from: data)
        vm.id = UUID().uuidString
        vm.state = "Powered Off"
        vm.createdAt = MVBConstants.utcNowString()
        vm.updatedAt = MVBConstants.utcNowString()
        try vm.validated()
        storage.saveVM(vm)
        storage.addLog(vmID: vm.id, level: "INFO", message: "Imported appliance '\(vm.name)' from \(url.lastPathComponent).")
        return vm
    }

    // MARK: - Virtual Media Registry (Zero External Tools)

    func listMedia() -> [VirtualDiskRecord] {
        storage.listMedia()
    }

    func createVirtualDisk(name: String, folder: String, sizeGB: Double, format: String) throws -> VirtualDiskRecord {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            throw NSError(domain: "MacVBox", code: 250, userInfo: [NSLocalizedDescriptionKey: "Disk name cannot be empty."])
        }
        let useNative = (format == "raw" || caps.qemuImg == nil)
        let ext = useNative ? "img" : format
        let fileName = clean.hasSuffix(".\(ext)") ? clean : "\(clean).\(ext)"
        let fullPath = (folder as NSString).appendingPathComponent(fileName)
        if useNative {
            try MVBNativeDiskManager.createSparseDisk(at: fullPath, sizeGB: sizeGB)
        } else {
            try MVBDiskManager.createDisk(qemuImgPath: caps.qemuImg, path: fullPath, sizeGB: sizeGB, format: format)
        }
        let rec = VirtualDiskRecord(name: fileName, path: fullPath, diskFormat: useNative ? "raw" : format, sizeGB: sizeGB, mediaType: "disk")
        storage.registerMedia(rec)
        return rec
    }

    func addExistingMedia(path: String, mediaType: String) -> VirtualDiskRecord {
        let ext = (path as NSString).pathExtension.lowercased()
        let fmt = (mediaType == "cdrom" || ext == "iso" || ext == "img") ? "raw" : (MVBConstants.validDiskFormats.contains(ext) ? ext : "raw")
        let attrs = try? FileManager.default.attributesOfItem(atPath: path)
        let bytes = (attrs?[.size] as? NSNumber)?.doubleValue ?? 0
        let gb = (bytes / (1024.0 * 1024.0 * 1024.0))
        let rec = VirtualDiskRecord(
            name: (path as NSString).lastPathComponent,
            path: path,
            diskFormat: fmt,
            sizeGB: (gb * 100).rounded() / 100,
            mediaType: ext == "iso" ? "cdrom" : mediaType
        )
        storage.registerMedia(rec)
        return rec
    }

    func resizeVirtualDisk(record: VirtualDiskRecord, sizeSpec: String) throws {
        if record.diskFormat == "raw" || record.path.hasSuffix(".img") || caps.qemuImg == nil {
            try MVBNativeDiskManager.resizeSparseDisk(at: record.path, sizeSpec: sizeSpec)
        } else {
            try MVBDiskManager.resizeDisk(qemuImgPath: caps.qemuImg, path: record.path, sizeSpec: sizeSpec)
        }
    }

    func inspectVirtualDisk(record: VirtualDiskRecord) throws -> String {
        if record.diskFormat == "raw" || record.path.hasSuffix(".img") || caps.qemuImg == nil {
            return try MVBNativeDiskManager.inspectDisk(at: record.path)
        }
        return try MVBDiskManager.inspectDisk(qemuImgPath: caps.qemuImg, path: record.path)
    }

    func convertVirtualDisk(record: VirtualDiskRecord, targetFormat: String) throws -> VirtualDiskRecord {
        let base = (record.path as NSString).deletingPathExtension
        let destPath = "\(base)_converted.\(targetFormat)"
        try MVBDiskManager.convertDisk(qemuImgPath: caps.qemuImg, sourcePath: record.path, destPath: destPath, targetFormat: targetFormat)
        return addExistingMedia(path: destPath, mediaType: "disk")
    }

    func removeMedia(id: String, deleteFile: Bool) {
        if deleteFile, let rec = storage.listMedia().first(where: { $0.id == id }) {
            try? FileManager.default.removeItem(atPath: rec.path)
        }
        storage.removeMedia(id: id)
    }

    // MARK: - Logs & Cleanup

    func listLogs(vmID: String) -> [VMLogEntry] {
        storage.listLogs(vmID: vmID)
    }

    func clearLogs(vmID: String) {
        storage.clearLogs(vmID: vmID)
    }

    func readRuntimeLog(vmID: String) -> String {
        let shortID = String(vmID.prefix(8))
        let path = runtimeLogPaths[vmID] ?? storage.runtimeDir.appendingPathComponent("qemu-\(shortID).log").path
        return (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
    }

    func readSerialLog(vmID: String) -> String {
        let shortID = String(vmID.prefix(8))
        let path = serialLogPaths[vmID] ?? storage.runtimeDir.appendingPathComponent("serial-\(shortID).log").path
        return (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
    }

    func shutdownAllHandles() {
        for (_, vz) in vzSessions {
            vz.forceStop { _ in }
        }
        vzSessions.removeAll()
        for (id, proc) in runningProcesses where proc.isRunning {
            if let sock = qmpSockets[id], FileManager.default.fileExists(atPath: sock) {
                _ = try? MVBQMPClient.sendOneShot(socketPath: sock) { client in
                    try client.quit()
                    return "ok"
                }
            }
            proc.terminate()
        }
        runningProcesses.removeAll()
    }
}
