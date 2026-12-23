import Darwin
import Foundation

// MARK: - QEMU Command & Host Capability Backend

enum MVBQEMUBackend {
    static func findBinary(named name: String, customPath: String = "") -> String? {
        let trimmed = customPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, FileManager.default.isExecutableFile(atPath: trimmed) {
            return trimmed
        }
        var searchDirs: [String] = []
        if let resURL = Bundle.main.resourceURL {
            searchDirs.append(resURL.appendingPathComponent("qemu/bin").path)
        }
        searchDirs.append(contentsOf: MVBConstants.qemuSearchDirs)
        if let envPath = ProcessInfo.processInfo.environment["PATH"] {
            for part in envPath.split(separator: ":") {
                let s = String(part)
                if !searchDirs.contains(s) { searchDirs.append(s) }
            }
        }
        for dir in searchDirs {
            let full = (dir as NSString).appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: full) {
                return full
            }
        }
        return nil
    }

    static func findFirstExisting(dirs: [String], filenames: [String]) -> String? {
        let fm = FileManager.default
        for dir in dirs {
            for file in filenames {
                let path = (dir as NSString).appendingPathComponent(file)
                if fm.fileExists(atPath: path) {
                    return path
                }
            }
        }
        return nil
    }

    static func checkHVFSupport() -> Bool {
        var supported: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let res = sysctlbyname("kern.hv_support", &supported, &size, nil, 0)
        return res == 0 && supported == 1
    }

    static func detectHostCapabilities(settings: AppSettings) -> HostCapabilities {
        let osVer = ProcessInfo.processInfo.operatingSystemVersionString
        let hostArch = MVBConstants.hostArch()
        let qemuAarch64 = findBinary(named: "qemu-system-aarch64", customPath: settings.qemuAarch64Path)
        let qemuX86 = findBinary(named: "qemu-system-x86_64", customPath: settings.qemuX86Path)
        let qemuImg = findBinary(named: "qemu-img", customPath: settings.qemuImgPath)

        let uefiAarch64Code = findFirstExisting(
            dirs: MVBConstants.uefiSearchDirs,
            filenames: ["edk2-aarch64-code.fd", "QEMU_EFI.fd"]
        )
        let uefiAarch64Vars = findFirstExisting(
            dirs: MVBConstants.uefiSearchDirs,
            filenames: ["edk2-arm-vars.fd", "edk2-aarch64-vars.fd"]
        )
        let uefiX86Code = findFirstExisting(
            dirs: MVBConstants.uefiSearchDirs,
            filenames: ["edk2-x86_64-code.fd", "OVMF_CODE.fd", "OVMF.fd"]
        )

        return HostCapabilities(
            osName: "macOS \(osVer)",
            hostArch: hostArch,
            ramMB: MVBConstants.hostRAMMB(),
            cpuCount: MVBConstants.hostCPUCount(),
            qemuAarch64: qemuAarch64,
            qemuX86: qemuX86,
            qemuImg: qemuImg,
            uefiAarch64Code: uefiAarch64Code,
            uefiAarch64Vars: uefiAarch64Vars,
            uefiX86Code: uefiX86Code,
            hvfSupported: checkHVFSupport()
        )
    }

    static func resolveAccelerator(vm: VMConfig, caps: HostCapabilities) -> String {
        let sameArch = (vm.architecture == caps.hostArch)
        if vm.accelerator == "hvf" {
            return (caps.hvfSupported && sameArch) ? "hvf" : "tcg"
        }
        if vm.accelerator == "tcg" {
            return "tcg"
        }
        return (caps.hvfSupported && sameArch) ? "hvf" : "tcg"
    }

    static func ensureVMNVRAM(vm: VMConfig, caps: HostCapabilities) -> String? {
        guard vm.architecture == "aarch64", let templateVars = caps.uefiAarch64Vars else {
            return nil
        }
        let vmDir = (vm.vmFolder as NSString).appendingPathComponent(vm.name)
        try? FileManager.default.createDirectory(atPath: vmDir, withIntermediateDirectories: true)
        let dst = (vmDir as NSString).appendingPathComponent("efivars-\(vm.id.prefix(8)).fd")
        if !FileManager.default.fileExists(atPath: dst) {
            try? FileManager.default.copyItem(atPath: templateVars, toPath: dst)
        }
        return FileManager.default.fileExists(atPath: dst) ? dst : nil
    }

    static func splitShellArgs(_ raw: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inSingle = false
        var inDouble = false
        var escape = false

        for ch in raw {
            if escape {
                current.append(ch)
                escape = false
                continue
            }
            if ch == "\\" && !inSingle {
                escape = true
                continue
            }
            if ch == "'" && !inDouble {
                inSingle.toggle()
                continue
            }
            if ch == "\"" && !inSingle {
                inDouble.toggle()
                continue
            }
            if ch.isWhitespace && !inSingle && !inDouble {
                if !current.isEmpty {
                    result.append(current)
                    current = ""
                }
                continue
            }
            current.append(ch)
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }

    static func buildQEMUCommand(
        vm: VMConfig,
        caps: HostCapabilities,
        mode: String = "normal",
        qmpSocketPath: String? = nil,
        serialLogPath: String? = nil
    ) -> [String] {
        let bin: String
        if vm.architecture == "aarch64" {
            bin = caps.qemuAarch64 ?? "qemu-system-aarch64"
        } else {
            bin = caps.qemuX86 ?? "qemu-system-x86_64"
        }

        let accel = resolveAccelerator(vm: vm, caps: caps)
        var cmd: [String] = [bin, "-name", vm.name]

        // Machine & Accelerator
        if vm.architecture == "aarch64" {
            if accel == "hvf" {
                cmd += ["-machine", "virt,highmem=on", "-accel", "hvf", "-cpu", "host"]
            } else {
                cmd += ["-machine", "virt,highmem=on", "-accel", "tcg", "-cpu", "cortex-a72"]
            }
        } else {
            let machineType = (vm.chipset == "pc") ? "pc" : "q35"
            if accel == "hvf" {
                cmd += ["-machine", machineType, "-accel", "hvf", "-cpu", "host"]
            } else {
                cmd += ["-machine", machineType, "-accel", "tcg", "-cpu", "max"]
            }
        }

        // Memory & CPUs
        cmd += ["-m", "\(vm.ramMB)", "-smp", "\(vm.cpus)"]

        // UEFI Firmware
        if vm.uefiEnabled {
            if vm.architecture == "aarch64", let code = caps.uefiAarch64Code {
                cmd += ["-drive", "if=pflash,format=raw,readonly=on,file=\(code)"]
                if let vars = ensureVMNVRAM(vm: vm, caps: caps) {
                    cmd += ["-drive", "if=pflash,format=raw,file=\(vars)"]
                }
            } else if vm.architecture == "x86_64", let code = caps.uefiX86Code {
                cmd += ["-drive", "if=pflash,format=raw,readonly=on,file=\(code)"]
            }
        }

        // Boot order (x86_64 supports -boot)
        if vm.architecture == "x86_64" && !vm.bootOrder.isEmpty {
            cmd += ["-boot", "order=\(vm.bootOrder)"]
        }

        // Display & Graphics
        if mode == "headless" || mode == "detachable" {
            let vncDisplay = max(0, vm.vncPort - 5900)
            cmd += ["-display", "none", "-vnc", "127.0.0.1:\(vncDisplay)"]
        } else {
            let cocoaOpts = vm.hiDPIRetina ? "cocoa,show-cursor=on" : "cocoa"
            cmd += ["-display", cocoaOpts]
        }

        switch vm.displayController {
        case "virtio-gpu":
            cmd += ["-device", "virtio-gpu-pci"]
        case "ramfb":
            cmd += ["-device", "ramfb"]
        case "qxl":
            cmd += ["-device", "qxl-vga,vgamem_mb=\(max(16, vm.vramMB))"]
        default:
            if vm.architecture == "x86_64" {
                cmd += ["-device", "VGA,vgamem_mb=\(max(16, vm.vramMB))"]
            } else {
                cmd += ["-device", "virtio-gpu-pci"]
            }
        }

        // USB & Input
        if vm.usbEnabled {
            cmd += ["-device", vm.usbController.isEmpty ? "qemu-xhci" : vm.usbController]
            cmd += ["-device", "usb-kbd", "-device", "usb-tablet"]
        }

        // Storage Controllers & Disks
        var addedAHCI = false
        var addedSCSI = false

        for (idx, disk) in vm.disks.enumerated() where !disk.path.isEmpty {
            let driveID = "drive\(idx)"
            let roFlag = disk.readOnly ? ",readonly=on" : ""
            cmd += ["-drive", "id=\(driveID),if=none,format=\(disk.diskFormat),file=\(disk.path)\(roFlag)"]

            switch disk.bus {
            case "sata":
                if !addedAHCI {
                    cmd += ["-device", "ahci,id=ahci0"]
                    addedAHCI = true
                }
                cmd += ["-device", "ide-hd,drive=\(driveID),bus=ahci0.\(idx)"]
            case "nvme":
                cmd += ["-device", "nvme,drive=\(driveID),serial=mvbnvme\(idx)"]
            case "ide":
                if vm.architecture == "x86_64" {
                    cmd += ["-device", "ide-hd,drive=\(driveID)"]
                } else {
                    cmd += ["-device", "virtio-blk-pci,drive=\(driveID)"]
                }
            default:
                cmd += ["-device", "virtio-blk-pci,drive=\(driveID)"]
            }
        }

        // Boot ISO / CD-ROM
        if !vm.isoPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            cmd += ["-drive", "id=cdrom0,if=none,media=cdrom,readonly=on,file=\(vm.isoPath)"]
            if vm.architecture == "aarch64" {
                if !addedSCSI {
                    cmd += ["-device", "virtio-scsi-pci,id=scsi0"]
                    addedSCSI = true
                }
                cmd += ["-device", "scsi-cd,drive=cdrom0,bus=scsi0.0"]
            } else {
                if !addedAHCI {
                    cmd += ["-device", "ahci,id=ahci0"]
                    addedAHCI = true
                }
                cmd += ["-device", "ide-cd,drive=cdrom0,bus=ahci0.\(vm.disks.count)"]
            }
        }

        // Audio
        if vm.audioEnabled {
            let drv = vm.audioDriver.isEmpty ? "coreaudio" : vm.audioDriver
            cmd += ["-audiodev", "\(drv),id=snd0", "-device", "intel-hda", "-device", "hda-duplex,audiodev=snd0"]
        }

        // Network Adapters
        for (idx, nic) in vm.networkAdapters.enumerated() where nic.enabled && nic.mode != "Not Attached" {
            let netID = "net\(idx)"
            switch nic.mode {
            case "Shared (vmnet-shared)":
                cmd += ["-netdev", "vmnet-shared,id=\(netID)"]
            case "Bridged (vmnet-bridged)":
                cmd += ["-netdev", "vmnet-bridged,id=\(netID),ifname=\(nic.bridgeInterface)"]
            case "Host-Only (vmnet-host)":
                cmd += ["-netdev", "vmnet-host,id=\(netID)"]
            default:
                var netOpt = "user,id=\(netID)"
                for pf in nic.portForwards {
                    netOpt += ",hostfwd=\(pf.protocolType):\(pf.hostIP):\(pf.hostPort)-:\(pf.guestPort)"
                }
                cmd += ["-netdev", netOpt]
            }
            cmd += ["-device", "\(nic.model),netdev=\(netID),mac=\(nic.macAddress)"]
        }

        // Shared Folders (virtfs / 9p)
        for (idx, sf) in vm.sharedFolders.enumerated() where !sf.hostPath.isEmpty {
            let sec = sf.readOnly ? ",readonly=on" : ""
            cmd += ["-virtfs", "local,path=\(sf.hostPath),mount_tag=\(sf.name),security_model=mapped-xattr,id=fsdev\(idx)\(sec)"]
        }

        // Serial Console Log
        if vm.serialEnabled, let sPath = serialLogPath, !sPath.isEmpty {
            cmd += ["-serial", "file:\(sPath)"]
        }

        // QMP Control Socket
        if let qPath = qmpSocketPath, !qPath.isEmpty {
            cmd += ["-qmp", "unix:\(qPath),server=on,wait=off"]
        }

        // Extra Custom QEMU Arguments
        let extra = vm.extraArgs.trimmingCharacters(in: .whitespacesAndNewlines)
        if !extra.isEmpty {
            cmd += splitShellArgs(extra)
        }

        return cmd
    }

    static func formatCommandForDisplay(_ args: [String]) -> String {
        args.map { arg in
            if arg.contains(" ") || arg.contains("\"") || arg.contains("'") {
                return "'\(arg.replacingOccurrences(of: "'", with: "'\\''"))'"
            }
            return arg
        }.joined(separator: " ")
    }
}

// MARK: - qemu-img Disk & Snapshot Manager

enum MVBDiskManager {
    struct CommandOutput {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    static func runQemuImg(qemuImgPath: String?, args: [String]) throws -> CommandOutput {
        guard let bin = qemuImgPath, !bin.isEmpty, FileManager.default.isExecutableFile(atPath: bin) else {
            throw NSError(
                domain: "MacVBox",
                code: 100,
                userInfo: [NSLocalizedDescriptionKey: "qemu-img not found. Install QEMU with Homebrew: brew install qemu"]
            )
        }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: bin)
        proc.arguments = args
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        try proc.run()
        proc.waitUntilExit()

        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        let outStr = String(data: outData, encoding: .utf8) ?? ""
        let errStr = String(data: errData, encoding: .utf8) ?? ""

        if proc.terminationStatus != 0 {
            let msg = errStr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? outStr : errStr
            throw NSError(domain: "MacVBox", code: Int(proc.terminationStatus), userInfo: [
                NSLocalizedDescriptionKey: msg.trimmingCharacters(in: .whitespacesAndNewlines)
            ])
        }
        return CommandOutput(status: proc.terminationStatus, stdout: outStr, stderr: errStr)
    }

    static func createDisk(qemuImgPath: String?, path: String, sizeGB: Double, format: String) throws {
        let parent = (path as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)
        let sizeMB = max(128, Int((sizeGB * 1024.0).rounded()))
        _ = try runQemuImg(qemuImgPath: qemuImgPath, args: ["create", "-f", format, path, "\(sizeMB)M"])
    }

    static func createLinkedCloneDisk(qemuImgPath: String?, backingPath: String, newPath: String) throws {
        let parent = (newPath as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)
        _ = try runQemuImg(
            qemuImgPath: qemuImgPath,
            args: ["create", "-f", "qcow2", "-F", "qcow2", "-b", backingPath, newPath]
        )
    }

    static func resizeDisk(qemuImgPath: String?, path: String, sizeSpec: String) throws {
        let spec = sizeSpec.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !spec.isEmpty else {
            throw NSError(domain: "MacVBox", code: 101, userInfo: [NSLocalizedDescriptionKey: "Size specification is required (e.g. +10G or 40G)."])
        }
        _ = try runQemuImg(qemuImgPath: qemuImgPath, args: ["resize", path, spec])
    }

    static func inspectDisk(qemuImgPath: String?, path: String) throws -> String {
        let out = try runQemuImg(qemuImgPath: qemuImgPath, args: ["info", path])
        return out.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func convertDisk(qemuImgPath: String?, sourcePath: String, destPath: String, targetFormat: String) throws {
        let parent = (destPath as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)
        _ = try runQemuImg(qemuImgPath: qemuImgPath, args: ["convert", "-O", targetFormat, sourcePath, destPath])
    }

    static func createSnapshot(qemuImgPath: String?, diskPath: String, name: String) throws {
        _ = try runQemuImg(qemuImgPath: qemuImgPath, args: ["snapshot", "-c", name, diskPath])
    }

    static func restoreSnapshot(qemuImgPath: String?, diskPath: String, name: String) throws {
        _ = try runQemuImg(qemuImgPath: qemuImgPath, args: ["snapshot", "-a", name, diskPath])
    }

    static func deleteSnapshot(qemuImgPath: String?, diskPath: String, name: String) throws {
        _ = try runQemuImg(qemuImgPath: qemuImgPath, args: ["snapshot", "-d", name, diskPath])
    }
}

// MARK: - Native POSIX Unix-Socket QMP Client

final class MVBQMPClient {
    let socketPath: String
    private var fd: Int32 = -1
    private var readBuffer = Data()

    init(socketPath: String) {
        self.socketPath = socketPath
    }

    deinit {
        close()
    }

    func connect(timeoutSeconds: Int = 3) throws {
        let sock = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard sock >= 0 else {
            throw NSError(domain: "MacVBox.QMP", code: Int(errno), userInfo: [NSLocalizedDescriptionKey: "Failed to create Unix socket."])
        }

        var tv = timeval(tv_sec: timeoutSeconds, tv_usec: 0)
        setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(sock, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(socketPath.utf8)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path) - 1
        guard pathBytes.count <= maxLen else {
            Darwin.close(sock)
            throw NSError(domain: "MacVBox.QMP", code: 2, userInfo: [NSLocalizedDescriptionKey: "QMP socket path too long."])
        }
        withUnsafeMutableBytes(of: &addr.sun_path) { rawBuf in
            for i in 0..<pathBytes.count {
                rawBuf[i] = pathBytes[i]
            }
            rawBuf[pathBytes.count] = 0
        }

        let addrLen = socklen_t(MemoryLayout<sockaddr_un>.size)
        let res = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                Darwin.connect(sock, saPtr, addrLen)
            }
        }
        guard res == 0 else {
            let code = errno
            Darwin.close(sock)
            throw NSError(domain: "MacVBox.QMP", code: Int(code), userInfo: [NSLocalizedDescriptionKey: "Could not connect to QMP socket (\(String(cString: strerror(code))))."])
        }

        self.fd = sock
        // Read QMP greeting
        _ = try readJSONLine()
        // Negotiate capabilities
        _ = try execute(command: "qmp_capabilities")
    }

    func close() {
        if fd >= 0 {
            Darwin.close(fd)
            fd = -1
        }
        readBuffer.removeAll(keepingCapacity: false)
    }

    private func sendLine(_ line: String) throws {
        guard fd >= 0 else {
            throw NSError(domain: "MacVBox.QMP", code: 3, userInfo: [NSLocalizedDescriptionKey: "QMP socket is not connected."])
        }
        let payload = Array((line + "\n").utf8)
        var sent = 0
        while sent < payload.count {
            let n = payload.withUnsafeBytes { ptr in
                Darwin.send(fd, ptr.baseAddress!.advanced(by: sent), payload.count - sent, 0)
            }
            if n <= 0 {
                throw NSError(domain: "MacVBox.QMP", code: Int(errno), userInfo: [NSLocalizedDescriptionKey: "Failed to write to QMP socket."])
            }
            sent += n
        }
    }

    private func readJSONLine() throws -> [String: Any] {
        guard fd >= 0 else {
            throw NSError(domain: "MacVBox.QMP", code: 3, userInfo: [NSLocalizedDescriptionKey: "QMP socket is not connected."])
        }
        var chunk = [UInt8](repeating: 0, count: 4096)
        while true {
            if let nlIndex = readBuffer.firstIndex(of: 0x0A) {
                let lineData = readBuffer.subdata(in: 0..<nlIndex)
                readBuffer.removeSubrange(0...nlIndex)
                if let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] {
                    // Skip asynchronous QMP event frames
                    if obj["event"] != nil {
                        continue
                    }
                    return obj
                }
                continue
            }
            let n = Darwin.recv(fd, &chunk, chunk.count, 0)
            if n <= 0 {
                throw NSError(domain: "MacVBox.QMP", code: Int(errno), userInfo: [NSLocalizedDescriptionKey: "QMP socket closed or timed out."])
            }
            readBuffer.append(contentsOf: chunk[0..<n])
        }
    }

    @discardableResult
    func execute(command: String, arguments: [String: Any]? = nil) throws -> [String: Any] {
        var req: [String: Any] = ["execute": command]
        if let args = arguments {
            req["arguments"] = args
        }
        let data = try JSONSerialization.data(withJSONObject: req)
        let str = String(data: data, encoding: .utf8) ?? "{}"
        try sendLine(str)
        let resp = try readJSONLine()
        if let err = resp["error"] as? [String: Any] {
            let desc = (err["desc"] as? String) ?? "QMP command error"
            throw NSError(domain: "MacVBox.QMP", code: 4, userInfo: [NSLocalizedDescriptionKey: desc])
        }
        return resp
    }

    func stop() throws { _ = try execute(command: "stop") }
    func cont() throws { _ = try execute(command: "cont") }
    func systemPowerdown() throws { _ = try execute(command: "system_powerdown") }
    func systemReset() throws { _ = try execute(command: "system_reset") }
    func quit() throws { _ = try execute(command: "quit") }

    func humanMonitorCommand(_ cmdLine: String) throws -> String {
        let resp = try execute(command: "human-monitor-command", arguments: ["command-line": cmdLine])
        return (resp["return"] as? String) ?? ""
    }

    static func sendOneShot(socketPath: String, block: (MVBQMPClient) throws -> String) throws -> String {
        let client = MVBQMPClient(socketPath: socketPath)
        try client.connect(timeoutSeconds: 3)
        defer { client.close() }
        return try block(client)
    }
}
