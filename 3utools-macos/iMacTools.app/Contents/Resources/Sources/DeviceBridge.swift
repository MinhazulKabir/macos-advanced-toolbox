import Darwin
import Foundation
import ImageIO
import Security
import UniformTypeIdentifiers

// MARK: - SecureTransport POSIX Socket Callbacks (Pure Apple Security.framework)

private func imtSSLRead(connection: SSLConnectionRef, data: UnsafeMutableRawPointer, dataLength: UnsafeMutablePointer<Int>) -> OSStatus {
    let fd = connection.load(as: Int32.self)
    let requested = dataLength.pointee
    var total = 0
    while total < requested {
        let n = Darwin.recv(fd, data.advanced(by: total), requested - total, 0)
        if n > 0 {
            total += n
        } else if n == 0 {
            dataLength.pointee = total
            return OSStatus(errSSLClosedGraceful)
        } else {
            dataLength.pointee = total
            if errno == EAGAIN || errno == EWOULDBLOCK { return OSStatus(errSSLWouldBlock) }
            return OSStatus(errSSLClosedAbort)
        }
    }
    dataLength.pointee = total
    return noErr
}

private func imtSSLWrite(connection: SSLConnectionRef, data: UnsafeRawPointer, dataLength: UnsafeMutablePointer<Int>) -> OSStatus {
    let fd = connection.load(as: Int32.self)
    let requested = dataLength.pointee
    var total = 0
    while total < requested {
        let n = Darwin.send(fd, data.advanced(by: total), requested - total, 0)
        if n > 0 {
            total += n
        } else {
            dataLength.pointee = total
            if errno == EAGAIN || errno == EWOULDBLOCK { return OSStatus(errSSLWouldBlock) }
            return OSStatus(errSSLClosedAbort)
        }
    }
    dataLength.pointee = total
    return noErr
}

// MARK: - TLS-Capable Apple Lockdownd / DiagnosticsRelay Channel

private final class IMTLockdownChannel {
    let fd: Int32
    private var fdPtr: UnsafeMutablePointer<Int32>?
    private var sslCtx: SSLContext?

    init(fd: Int32) {
        self.fd = fd
    }

    deinit {
        close()
    }

    func close() {
        if let ctx = sslCtx {
            SSLClose(ctx)
            sslCtx = nil
        }
        if let ptr = fdPtr {
            ptr.deallocate()
            fdPtr = nil
        }
        Darwin.close(fd)
    }

    func enableTLS(identity: SecIdentity) -> Bool {
        guard let ctx = SSLCreateContext(kCFAllocatorDefault, .clientSide, .streamType) else { return false }
        let ptr = UnsafeMutablePointer<Int32>.allocate(capacity: 1)
        ptr.pointee = fd
        fdPtr = ptr

        guard SSLSetIOFuncs(ctx, imtSSLRead, imtSSLWrite) == noErr,
              SSLSetConnection(ctx, ptr) == noErr,
              SSLSetSessionOption(ctx, .breakOnServerAuth, true) == noErr,
              SSLSetCertificate(ctx, [identity] as CFArray) == noErr else {
            return false
        }

        var status = SSLHandshake(ctx)
        while status == errSSLWouldBlock || status == OSStatus(-9841) {
            status = SSLHandshake(ctx)
        }
        if status == noErr {
            sslCtx = ctx
            return true
        }
        return false
    }

    private func writeBytes(_ data: Data) -> Bool {
        if let ctx = sslCtx {
            var offset = 0
            while offset < data.count {
                var processed = 0
                let status = data.withUnsafeBytes { raw -> OSStatus in
                    guard let base = raw.baseAddress else { return OSStatus(errSSLClosedAbort) }
                    return SSLWrite(ctx, base.advanced(by: offset), data.count - offset, &processed)
                }
                if status != noErr && status != errSSLWouldBlock { return false }
                offset += processed
                if processed == 0 && status != noErr { return false }
            }
            return true
        }
        var offset = 0
        while offset < data.count {
            let n = data.withUnsafeBytes { raw -> Int in
                guard let base = raw.baseAddress else { return -1 }
                return Darwin.send(fd, base.advanced(by: offset), data.count - offset, 0)
            }
            if n <= 0 { return false }
            offset += n
        }
        return true
    }

    private func readBytes(_ count: Int) -> Data? {
        guard count > 0 && count < 8_388_608 else { return nil }
        var buf = Data(count: count)
        var offset = 0
        if let ctx = sslCtx {
            while offset < count {
                var processed = 0
                let status = buf.withUnsafeMutableBytes { raw -> OSStatus in
                    guard let base = raw.baseAddress else { return OSStatus(errSSLClosedAbort) }
                    return SSLRead(ctx, base.advanced(by: offset), count - offset, &processed)
                }
                offset += processed
                if status == errSSLWouldBlock { continue }
                if status != noErr && offset < count { return nil }
            }
            return buf
        }
        while offset < count {
            let n = buf.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return -1 }
                return Darwin.recv(fd, base.advanced(by: offset), count - offset, 0)
            }
            if n <= 0 { return nil }
            offset += n
        }
        return buf
    }

    func exchange(_ request: [String: Any]) -> [String: Any]? {
        guard let xml = try? PropertyListSerialization.data(fromPropertyList: request, format: .xml, options: 0) else { return nil }
        var frame = Data()
        var beLen = UInt32(xml.count).bigEndian
        frame.append(Data(bytes: &beLen, count: 4))
        frame.append(xml)

        guard writeBytes(frame), let lenBuf = readBytes(4) else { return nil }
        let respLen = Int(lenBuf.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian })
        guard respLen > 0, let respBody = readBytes(respLen) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: respBody, options: [], format: nil)) as? [String: Any]
    }
}

// MARK: - Pure Native Apple USB / usbmuxd / diagnostics_relay / AppleSmartBattery / ImageIO Bridge

final class IMTDeviceBridge {
    static let shared = IMTDeviceBridge()
    private var syslogProcess: Process?
    private let syslogLock = NSLock()
    private let cacheLock = NSLock()
    private var deviceIDCache: [String: Int] = [:]
    private var rawSerialCache: [String: String] = [:]
    private var identityCache: [String: SecIdentity] = [:]
    private var tempKeychains: [SecKeychain] = []

    private init() {
        IMTConstants.ensureDirectories()
    }

    // MARK: - Process Runner

    struct CmdResult {
        let exitCode: Int32
        let stdout: String
        let stderr: String
    }

    func runCommand(_ executable: String, args: [String], timeoutSec: TimeInterval = 15) -> CmdResult {
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            return CmdResult(exitCode: -1, stdout: "", stderr: "Executable not found: \(executable)")
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = args

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        var outData = Data()
        var errData = Data()
        let group = DispatchGroup()

        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }

        do { try proc.run() } catch {
            return CmdResult(exitCode: -1, stdout: "", stderr: error.localizedDescription)
        }

        let deadline = Date().addingTimeInterval(timeoutSec)
        while proc.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.04) }
        if proc.isRunning { proc.terminate() }
        proc.waitUntilExit()
        _ = group.wait(timeout: .now() + 2.0)

        return CmdResult(
            exitCode: proc.terminationStatus,
            stdout: String(data: outData, encoding: .utf8) ?? "",
            stderr: String(data: errData, encoding: .utf8) ?? ""
        )
    }

    // MARK: - Native POSIX /var/run/usbmuxd Client

    private func connectUnixSocket(_ path: String) -> Int32? {
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }

        var tv = timeval(tv_sec: 4, tv_usec: 0)
        var noSigPipe: Int32 = 1
        _ = withUnsafePointer(to: &tv) { setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, $0, socklen_t(MemoryLayout<timeval>.size)) }
        _ = withUnsafePointer(to: &tv) { setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, $0, socklen_t(MemoryLayout<timeval>.size)) }
        _ = withUnsafePointer(to: &noSigPipe) { setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, $0, socklen_t(MemoryLayout<Int32>.size)) }

        var addr = sockaddr_un()
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(path.utf8)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path) - 1
        guard pathBytes.count <= maxLen else { Darwin.close(fd); return nil }
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            for i in 0..<pathBytes.count { raw[i] = pathBytes[i] }
            raw[pathBytes.count] = 0
        }

        let res = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard res == 0 else { Darwin.close(fd); return nil }
        return fd
    }

    private func readExact(fd: Int32, count: Int) -> Data? {
        guard count > 0 && count < 8_388_608 else { return nil }
        var buf = Data(count: count)
        var offset = 0
        while offset < count {
            let n = buf.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return -1 }
                return Darwin.recv(fd, base.advanced(by: offset), count - offset, 0)
            }
            if n <= 0 { return nil }
            offset += n
        }
        return buf
    }

    private func writeAll(fd: Int32, data: Data) -> Bool {
        var offset = 0
        while offset < data.count {
            let n = data.withUnsafeBytes { raw -> Int in
                guard let base = raw.baseAddress else { return -1 }
                return Darwin.send(fd, base.advanced(by: offset), data.count - offset, 0)
            }
            if n <= 0 { return false }
            offset += n
        }
        return true
    }

    private func usbmuxdRequest(_ payload: [String: Any], fd: Int32, tag: UInt32 = 1) -> [String: Any]? {
        guard let plistData = try? PropertyListSerialization.data(fromPropertyList: payload, format: .xml, options: 0) else { return nil }
        let totalLen = UInt32(16 + plistData.count)
        var packet = Data()
        var leLen = totalLen.littleEndian
        var leVer = UInt32(1).littleEndian
        var leType = UInt32(8).littleEndian
        var leTag = tag.littleEndian
        packet.append(Data(bytes: &leLen, count: 4))
        packet.append(Data(bytes: &leVer, count: 4))
        packet.append(Data(bytes: &leType, count: 4))
        packet.append(Data(bytes: &leTag, count: 4))
        packet.append(plistData)

        guard writeAll(fd: fd, data: packet), let header = readExact(fd: fd, count: 16) else { return nil }
        let respLen = header.withUnsafeBytes { $0.load(as: UInt32.self).littleEndian }
        let bodyLen = Int(respLen) - 16
        guard bodyLen > 0, let body = readExact(fd: fd, count: bodyLen) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: body, options: [], format: nil)) as? [String: Any]
    }

    private func openUsbmuxdPort(deviceID: Int, port: UInt16) -> Int32? {
        guard let fd = connectUnixSocket("/var/run/usbmuxd") else { return nil }
        let req: [String: Any] = [
            "MessageType": "Connect",
            "DeviceID": deviceID,
            "PortNumber": Int(port.bigEndian),
            "ClientVersionString": "iMacTools-3.2",
            "ProgName": "iMacTools"
        ]
        guard let resp = usbmuxdRequest(req, fd: fd, tag: 2),
              (resp["Number"] as? Int ?? -1) == 0 else {
            Darwin.close(fd)
            return nil
        }
        return fd
    }

    // MARK: - Pairing Record & TLS Identity (Zero External Dependencies)

    private struct PairRecord {
        let hostID: String
        let systemBUID: String
        let hostCert: Data
        let hostKey: Data
    }

    private func readPairRecord(pairID: String) -> PairRecord? {
        let candidates = [pairID, formatUDID(pairID), pairID.replacingOccurrences(of: "-", with: "")]
        for cand in candidates {
            guard let fd = connectUnixSocket("/var/run/usbmuxd") else { continue }
            defer { Darwin.close(fd) }
            let req: [String: Any] = [
                "MessageType": "ReadPairRecord",
                "PairRecordID": cand,
                "ClientVersionString": "iMacTools-3.2",
                "ProgName": "iMacTools"
            ]
            guard let resp = usbmuxdRequest(req, fd: fd, tag: 3),
                  let rawData = resp["PairRecordData"] as? Data,
                  let plist = (try? PropertyListSerialization.propertyList(from: rawData, options: [], format: nil)) as? [String: Any],
                  let hostID = plist["HostID"] as? String,
                  let buid = plist["SystemBUID"] as? String,
                  let cert = plist["HostCertificate"] as? Data,
                  let key = plist["HostPrivateKey"] as? Data else {
                continue
            }
            return PairRecord(hostID: hostID, systemBUID: buid, hostCert: cert, hostKey: key)
        }
        return nil
    }

    private func buildSecIdentity(from pair: PairRecord, cacheKey: String) -> SecIdentity? {
        cacheLock.lock()
        if let cached = identityCache[cacheKey] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("imactools_tls_\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let certURL = dir.appendingPathComponent("cert.pem")
        let keyURL = dir.appendingPathComponent("key.pem")
        let p12URL = dir.appendingPathComponent("id.p12")
        let kcPath = dir.appendingPathComponent("ephemeral.keychain-db").path
        do {
            try pair.hostCert.write(to: certURL)
            try pair.hostKey.write(to: keyURL)
        } catch {
            try? FileManager.default.removeItem(at: dir)
            return nil
        }

        let res = runCommand("/usr/bin/openssl", args: [
            "pkcs12", "-export",
            "-in", certURL.path,
            "-inkey", keyURL.path,
            "-passout", "pass:imactools",
            "-out", p12URL.path
        ], timeoutSec: 8)
        guard res.exitCode == 0, let p12Data = try? Data(contentsOf: p12URL) else {
            try? FileManager.default.removeItem(at: dir)
            return nil
        }
        try? FileManager.default.removeItem(at: certURL)
        try? FileManager.default.removeItem(at: keyURL)
        try? FileManager.default.removeItem(at: p12URL)

        // Create an ephemeral private Keychain + app-only SecAccess so macOS NEVER prompts for Login Keychain password
        let pass = "imactools"
        var tempKC: SecKeychain?
        let kcStatus = SecKeychainCreate(kcPath, UInt32(pass.utf8.count), pass, false, nil, &tempKC)
        guard kcStatus == errSecSuccess, let kc = tempKC else {
            try? FileManager.default.removeItem(at: dir)
            return nil
        }
        _ = SecKeychainUnlock(kc, UInt32(pass.utf8.count), pass, true)

        var access: SecAccess?
        let accStatus = SecAccessCreate("iMacTools" as CFString, nil, &access)

        var optsDict: [String: Any] = [
            kSecImportExportPassphrase as String: pass,
            kSecImportExportKeychain as String: kc
        ]
        if accStatus == errSecSuccess, let acc = access {
            optsDict[kSecImportExportAccess as String] = acc
        }

        var rawItems: CFArray?
        guard SecPKCS12Import(p12Data as CFData, optsDict as CFDictionary, &rawItems) == errSecSuccess,
              let arr = rawItems as? [[String: Any]],
              let first = arr.first,
              let ident = first[kSecImportItemIdentity as String] else {
            SecKeychainDelete(kc)
            try? FileManager.default.removeItem(at: dir)
            return nil
        }

        let secID = (ident as! SecIdentity)
        cacheLock.lock()
        identityCache[cacheKey] = secID
        tempKeychains.append(kc)
        cacheLock.unlock()
        return secID
    }

    func cleanupTempKeychains() {
        cacheLock.lock()
        let kcs = tempKeychains
        tempKeychains.removeAll()
        identityCache.removeAll()
        cacheLock.unlock()
        for kc in kcs {
            SecKeychainDelete(kc)
        }
    }

    /// Reads REAL hardware AppleSmartBattery gas-gauge telemetry via authenticated TLS lockdownd -> diagnostics_relay!
    /// Returns original CycleCount, DesignCapacity, AppleRawMaxCapacity, NominalChargeCapacity, Temperature, Voltage, Serial —
    /// even when iPhone has a non-Apple-authorized replacement battery!
    private func fetchTrustedBatteryAndStorage(device: ConnectedDevice, deviceID: Int, rawSerial: String) -> (ConnectedDevice, BatteryInfo, StorageInfo) {
        var enriched = device
        var battery = BatteryInfo()
        battery.factoryDesignCapacity = IMTConstants.factoryDesignCapacity(for: device.productType)
        var storage = StorageInfo()

        guard let fd = openUsbmuxdPort(deviceID: deviceID, port: 62078) else { return (enriched, battery, storage) }
        let channel = IMTLockdownChannel(fd: fd)
        defer { channel.close() }

        var identity: SecIdentity? = nil
        if let pair = readPairRecord(pairID: rawSerial),
           let startResp = channel.exchange([
               "Request": "StartSession",
               "HostID": pair.hostID,
               "SystemBUID": pair.systemBUID,
               "Label": "iMacTools"
           ]) {
            let needSSL = (startResp["EnableSessionSSL"] as? Bool) ?? false
            if needSSL {
                if let secID = buildSecIdentity(from: pair, cacheKey: rawSerial), channel.enableTLS(identity: secID) {
                    identity = secID
                } else {
                    return (enriched, battery, storage)
                }
            }
        }

        // 0. Full trusted root GetValue (populates Serial, ModelNumber, RegionInfo, IMEI, ECID, WiFi MAC, ActivationState, Chip)
        if let rootResp = channel.exchange(["Request": "GetValue", "Label": "iMacTools"]),
           let vals = rootResp["Value"] as? [String: Any] {
            if let pt = vals["ProductType"] as? String, !pt.isEmpty {
                enriched.productType = pt
                enriched.marketingName = IMTConstants.marketingName(for: pt)
                battery.factoryDesignCapacity = IMTConstants.factoryDesignCapacity(for: pt)
            }
            if let dn = vals["DeviceName"] as? String, !dn.isEmpty { enriched.name = dn }
            if let pv = vals["ProductVersion"] as? String, !pv.isEmpty { enriched.iosVersion = pv }
            if let bv = vals["BuildVersion"] as? String, !bv.isEmpty { enriched.buildVersion = bv }
            if let sn = vals["SerialNumber"] as? String, !sn.isEmpty { enriched.serialNumber = sn }
            if let mn = vals["ModelNumber"] as? String, !mn.isEmpty { enriched.modelNumber = mn }
            if let ri = vals["RegionInfo"] as? String, !ri.isEmpty { enriched.regionInfo = ri }
            if let ec = vals["UniqueChipID"] { enriched.ecid = "\(ec)" }
            if let im = vals["InternationalMobileEquipmentIdentity"] as? String, !im.isEmpty { enriched.imei = im }
            if let wf = vals["WiFiAddress"] as? String, !wf.isEmpty { enriched.wifiMAC = wf }
            if let bt = vals["BluetoothAddress"] as? String, !bt.isEmpty { enriched.bluetoothMAC = bt }
            if let ac = vals["ActivationState"] as? String, !ac.isEmpty { enriched.activationState = ac }
            if let hp = vals["HardwarePlatform"] as? String, !hp.isEmpty { enriched.hardwarePlatform = hp }
            if let dc = vals["DeviceColor"] as? String, !dc.isEmpty { enriched.color = dc }
        }

        // 1. Battery domain via authenticated lockdownd
        if let batResp = channel.exchange(["Request": "GetValue", "Domain": "com.apple.mobile.battery", "Label": "iMacTools"]),
           let vals = batResp["Value"] as? [String: Any] {
            if let pct = intVal(vals["BatteryCurrentCapacity"]) { battery.currentPercent = pct }
            if let chg = vals["BatteryIsCharging"] as? Bool { battery.isCharging = chg }
            if let full = vals["FullyCharged"] as? Bool { battery.fullyCharged = full }
        }

        // 2. Disk usage domain via authenticated lockdownd
        if let diskResp = channel.exchange(["Request": "GetValue", "Domain": "com.apple.disk_usage", "Label": "iMacTools"]),
           let vals = diskResp["Value"] as? [String: Any] {
            if let td = int64Val(vals["TotalDiskCapacity"]) { storage.totalDiskBytes = td }
            if let tdc = int64Val(vals["TotalDataCapacity"]) { storage.totalDataCapacity = tdc }
            if let tda = int64Val(vals["TotalDataAvailable"]) { storage.totalDataAvailable = tda }
        }

        // 3. StartService("com.apple.mobile.diagnostics_relay") -> IORegistry(AppleSmartBattery) + GasGauge
        if let svcResp = channel.exchange([
            "Request": "StartService",
            "Service": "com.apple.mobile.diagnostics_relay",
            "Label": "iMacTools"
        ]), let portInt = intVal(svcResp["Port"]), portInt > 0, portInt < 65535 {
            let svcSSL = (svcResp["EnableServiceSSL"] as? Bool) ?? false
            if let diagFD = openUsbmuxdPort(deviceID: deviceID, port: UInt16(portInt)) {
                let diagCh = IMTLockdownChannel(fd: diagFD)
                defer { diagCh.close() }
                var tlsOK = true
                if svcSSL {
                    if let secID = identity {
                        tlsOK = diagCh.enableTLS(identity: secID)
                    } else {
                        tlsOK = false
                    }
                }
                if tlsOK {
                    if let ioResp = diagCh.exchange(["Request": "IORegistry", "EntryClass": "AppleSmartBattery"]),
                       let diag = ioResp["Diagnostics"] as? [String: Any],
                       let reg = diag["IORegistry"] as? [String: Any] {
                        applySmartBatteryDict(reg, into: &battery, source: "Live USB AppleSmartBattery BMS")
                    }
                    if battery.effectiveMaxMAh == 0 || battery.designCapacity == 0 || battery.temperatureC == 0 {
                        if let ggResp = diagCh.exchange(["Request": "GasGauge"]),
                           let diag = ggResp["Diagnostics"] as? [String: Any],
                           let gg = diag["GasGauge"] as? [String: Any] {
                            applySmartBatteryDict(gg, into: &battery, source: "Live USB GasGauge BMS")
                        }
                    }
                }
            }
        }

        return (enriched, battery, storage)
    }

    private func applySmartBatteryDict(_ reg: [String: Any], into battery: inout BatteryInfo, source: String) {
        // Merge nested BatteryData dictionary (iOS 17/18/26+ stores DesignCapacity, FccComp1, Qmax, CycleCount inside BatteryData)
        var dicts: [[String: Any]] = [reg]
        if let bd = reg["BatteryData"] as? [String: Any] { dicts.append(bd) }

        for d in dicts {
            if battery.cycleCount == 0, let c = intVal(d["CycleCount"]), c > 0 { battery.cycleCount = c }
            if battery.designCapacity == 0, let cap = intVal(d["DesignCapacity"]), cap > 500 { battery.designCapacity = cap }

            // Real / Raw Max Capacity in mAh (try AppleRawMaxCapacity, FullChargeCapacity, FccComp1, FccComp2, Qmax)
            if battery.rawMaxCapacity == 0 {
                if let r = intVal(d["AppleRawMaxCapacity"]), r > 500 { battery.rawMaxCapacity = r }
                else if let r = intVal(d["FullChargeCapacity"]), r > 500 { battery.rawMaxCapacity = r }
                else if let r = intVal(d["FccComp1"]), r > 500 { battery.rawMaxCapacity = r }
                else if let r = intVal(d["FccComp2"]), r > 500 { battery.rawMaxCapacity = r }
                else if let qArr = d["Qmax"] as? [Any], let firstQ = intVal(qArr.first), firstQ > 500 { battery.rawMaxCapacity = firstQ }
            }

            if battery.nominalMaxCapacity == 0, let n = intVal(d["NominalChargeCapacity"]), n > 500 {
                battery.nominalMaxCapacity = n
            }

            // MaxCapacity can be mAh (>500) OR percentage (1..100)
            if let mc = intVal(d["MaxCapacity"]) {
                if mc > 500 && battery.rawMaxCapacity == 0 {
                    battery.rawMaxCapacity = mc
                } else if mc > 0 && mc <= 105 && battery.reportedMaxPercent == 0 {
                    battery.reportedMaxPercent = mc
                }
            }

            if battery.rawCurrentCapacity == 0, let rc = intVal(d["AppleRawCurrentCapacity"]), rc > 0 {
                battery.rawCurrentCapacity = rc
            }
            if let pct = intVal(d["CurrentCapacity"]), pct > 0 && pct <= 100 { battery.currentPercent = pct }

            if battery.voltageMV == 0 {
                if let v = intVal(d["Voltage"]), v > 1000 { battery.voltageMV = v }
                else if let v = intVal(d["AppleRawBatteryVoltage"]), v > 1000 { battery.voltageMV = v }
            }
            if battery.amperageMA == 0, let a = intVal(d["InstantAmperage"]), a != 0 { battery.amperageMA = a }

            if battery.temperatureC == 0 {
                if let t = intVal(d["Temperature"]) ?? intVal(d["VirtualTemperature"]), t > 0 {
                    if t > 20000 { battery.temperatureC = Double(t) / 1000.0 }
                    else if t > 1000 { battery.temperatureC = Double(t) / 100.0 }
                    else if t > 100 { battery.temperatureC = Double(t) / 10.0 }
                    else { battery.temperatureC = Double(t) }
                }
            }

            if battery.batterySerial.isEmpty {
                if let s = d["Serial"] as? String, !s.isEmpty { battery.batterySerial = s }
                else if let s = d["BatterySerialNumber"] as? String, !s.isEmpty { battery.batterySerial = s }
            }

            if let chg = d["IsCharging"] as? Bool { battery.isCharging = chg }
            if let full = d["FullyCharged"] as? Bool { battery.fullyCharged = full }
        }

        if battery.effectiveDesignMAh > 0 || battery.cycleCount > 0 || battery.effectiveMaxMAh > 0 {
            battery.sourceLabel = source
        }
    }

    /// Parses an iPhone Analytics-*.ips file (Settings -> Privacy -> Analytics Data) for real BMS health & cycle count!
    func parseAnalyticsIPS(at url: URL) -> (Bool, BatteryInfo?, String) {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            return (false, nil, "Could not read Analytics file.")
        }
        var bat = BatteryInfo()
        func findInt(_ key: String) -> Int? {
            let pattern = "\"\(key)\"\\s*:\\s*([0-9]+)"
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let r = Range(m.range(at: 1), in: text) else { return nil }
            return Int(text[r])
        }

        if let c = findInt("last_value_CycleCount") ?? findInt("CycleCount") { bat.cycleCount = c }
        if let d = findInt("last_value_DesignCapacity") ?? findInt("DesignCapacity") { bat.designCapacity = d }
        if let r = findInt("last_value_RawMaxCapacity") ?? findInt("last_value_AppleRawMaxCapacity") ?? findInt("AppleRawMaxCapacity") {
            bat.rawMaxCapacity = r
        }
        if let n = findInt("last_value_NominalChargeCapacity") ?? findInt("NominalChargeCapacity") {
            bat.nominalMaxCapacity = n
        }
        if let maxPct = findInt("last_value_MaximumCapacityPercent"), bat.designCapacity == 0 {
            bat.designCapacity = 100
            bat.rawMaxCapacity = maxPct
        }
        bat.sourceLabel = "iPhone Analytics (.ips)"

        if bat.cycleCount > 0 || bat.healthPercent > 0 {
            return (true, bat, "Extracted Original Battery Health: \(bat.healthPercent)% • Cycle Count: \(bat.cycleCount)")
        }
        return (false, nil, "No AppleSmartBattery metrics found in \(url.lastPathComponent). Choose a daily 'Analytics-YYYY-MM-DD-*.ips' file.")
    }

    private func intVal(_ any: Any?) -> Int? {
        if let i = any as? Int { return i }
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String { return Int(s) }
        return nil
    }

    private func int64Val(_ any: Any?) -> Int64? {
        if let i = any as? Int64 { return i }
        if let i = any as? Int { return Int64(i) }
        if let n = any as? NSNumber { return n.int64Value }
        return nil
    }

    // MARK: - Basic Unencrypted Lockdownd Query (Fallback before Trust)

    private func queryLockdowndBasicValues(deviceID: Int) -> [String: Any] {
        guard let fd = openUsbmuxdPort(deviceID: deviceID, port: 62078) else { return [:] }
        let ch = IMTLockdownChannel(fd: fd)
        defer { ch.close() }
        if let resp = ch.exchange(["Request": "GetValue", "Label": "iMacTools"]),
           let vals = resp["Value"] as? [String: Any] {
            return vals
        }
        return [:]
    }

    private func normalizeUDID(_ raw: String) -> String {
        raw.replacingOccurrences(of: "-", with: "").uppercased()
    }

    private func formatUDID(_ raw: String) -> String {
        let clean = raw.replacingOccurrences(of: "-", with: "")
        if clean.count == 24 { return "\(clean.prefix(8))-\(clean.dropFirst(8))" }
        return raw
    }

    private func discoverViaUsbmuxd() -> [(ConnectedDevice, Int, String)] {
        guard let fd = connectUnixSocket("/var/run/usbmuxd") else { return [] }
        defer { Darwin.close(fd) }

        let req: [String: Any] = [
            "MessageType": "ListDevices",
            "ClientVersionString": "iMacTools-3.2",
            "ProgName": "iMacTools"
        ]
        guard let resp = usbmuxdRequest(req, fd: fd, tag: 1),
              let list = resp["DeviceList"] as? [[String: Any]] else { return [] }

        var results: [(ConnectedDevice, Int, String)] = []
        for entry in list {
            guard let props = entry["Properties"] as? [String: Any] else { continue }
            let devID = (entry["DeviceID"] as? Int) ?? (props["DeviceID"] as? Int) ?? 0
            let rawSerial = (props["SerialNumber"] as? String) ?? "USB-\(devID)"
            let udid = formatUDID(rawSerial)
            let connType = (props["ConnectionType"] as? String) ?? "USB"
            let vals = devID > 0 ? queryLockdowndBasicValues(deviceID: devID) : [:]

            let productType = (vals["ProductType"] as? String) ?? ""
            let marketing = productType.isEmpty ? "Apple iOS Device" : IMTConstants.marketingName(for: productType)
            let name = (vals["DeviceName"] as? String) ?? marketing
            let iosVer = (vals["ProductVersion"] as? String) ?? "Connected (Unlock & Trust)"
            let buildVer = (vals["BuildVersion"] as? String) ?? ""
            let serial = (vals["SerialNumber"] as? String) ?? ""
            let modelNum = (vals["ModelNumber"] as? String) ?? ""
            let region = (vals["RegionInfo"] as? String) ?? ""
            let ecidVal = vals["UniqueChipID"].map { "\($0)" } ?? ""
            let imei = (vals["InternationalMobileEquipmentIdentity"] as? String) ?? ""
            let wifi = (vals["WiFiAddress"] as? String) ?? ""
            let bt = (vals["BluetoothAddress"] as? String) ?? ""
            let actState = (vals["ActivationState"] as? String) ?? "USB Connected"
            let hwPlatform = (vals["HardwarePlatform"] as? String) ?? ""
            let color = (vals["DeviceColor"] as? String) ?? ""

            results.append((ConnectedDevice(
                udid: udid, name: name, productType: productType, marketingName: marketing,
                iosVersion: iosVer, buildVersion: buildVer, connectionType: connType,
                serialNumber: serial, modelNumber: modelNum, regionInfo: region,
                ecid: ecidVal, imei: imei, wifiMAC: wifi, bluetoothMAC: bt,
                activationState: actState, hardwarePlatform: hwPlatform, color: color,
                lastSeen: IMTConstants.isoTimestamp(), isOnline: true, devicectlIdentifier: udid
            ), devID, rawSerial))
        }
        return results
    }

    // MARK: - Native Apple IORegistry USB Hardware Discovery

    private func discoverViaIOReg() -> [ConnectedDevice] {
        let res = runCommand("/usr/sbin/ioreg", args: ["-r", "-c", "IOUSBHostDevice", "-l", "-w", "0"], timeoutSec: 8)
        guard res.exitCode == 0, !res.stdout.isEmpty else { return [] }

        var found: [ConnectedDevice] = []
        for block in res.stdout.components(separatedBy: "+-o ") {
            let isApple = block.contains("\"idVendor\" = 1452") || block.contains("\"USB Vendor Name\" = \"Apple Inc.\"")
            if !isApple { continue }

            let prodName = extractIORegString(block, key: "USB Product Name")
                ?? extractIORegString(block, key: "kUSBProductString") ?? ""
            let lower = prodName.lowercased()
            let idProduct = extractIORegInt(block, key: "idProduct") ?? 0
            let isMobileID = (idProduct >= 0x1290 && idProduct <= 0x12af) || idProduct == 0x1281 || idProduct == 0x1227
            guard lower.contains("iphone") || lower.contains("ipad") || lower.contains("ipod") || isMobileID else { continue }

            let rawSerial = extractIORegString(block, key: "USB Serial Number")
                ?? extractIORegString(block, key: "kUSBSerialNumberString") ?? "USB-\(idProduct)"
            let udid = formatUDID(rawSerial)
            let modeLabel = idProduct == 0x1281 ? "Recovery Mode" : (idProduct == 0x1227 ? "DFU Mode" : "USB Connected")
            let displayName = prodName.isEmpty ? "Apple iPhone" : prodName

            found.append(ConnectedDevice(
                udid: udid, name: displayName, productType: displayName, marketingName: displayName,
                iosVersion: modeLabel, buildVersion: "", connectionType: "USB",
                serialNumber: "", modelNumber: "", regionInfo: "", ecid: "", imei: "",
                wifiMAC: "", bluetoothMAC: "",
                activationState: (idProduct == 0x1281 || idProduct == 0x1227) ? modeLabel : "USB Detected (Unlock & Trust)",
                hardwarePlatform: "Apple Silicon", color: "",
                lastSeen: IMTConstants.isoTimestamp(), isOnline: true, devicectlIdentifier: udid
            ))
        }
        return found
    }

    private func extractIORegString(_ block: String, key: String) -> String? {
        let token = "\"\(key)\" = \""
        guard let r = block.range(of: token) else { return nil }
        let rest = block[r.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        return String(rest[..<end])
    }

    private func extractIORegInt(_ block: String, key: String) -> Int? {
        let token = "\"\(key)\" = "
        guard let r = block.range(of: token) else { return nil }
        let digits = block[r.upperBound...].prefix { $0.isNumber }
        return Int(digits)
    }

    private func discoverViaUSBProfiler() -> [ConnectedDevice] {
        var found: [ConnectedDevice] = []
        for dataType in ["SPUSBHostDataType", "SPUSBDataType"] {
            let res = runCommand("/usr/sbin/system_profiler", args: [dataType, "-json"], timeoutSec: 10)
            guard res.exitCode == 0,
                  let data = res.stdout.data(using: .utf8),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let buses = root[dataType] as? [[String: Any]] else { continue }

            func walk(_ items: [[String: Any]]) {
                for item in items {
                    let name = (item["_name"] as? String) ?? ""
                    let vendor = ((item["vendor_id"] as? String) ?? "").lowercased()
                    let mfg = ((item["manufacturer"] as? String) ?? "").lowercased()
                    let isApple = vendor.contains("0x05ac") || vendor.contains("apple") || mfg.contains("apple")
                    if isApple && (name.localizedCaseInsensitiveContains("iPhone") || name.localizedCaseInsensitiveContains("iPad")) {
                        let rawSerial = (item["serial_num"] as? String) ?? (item["USBSerialNumber"] as? String) ?? "USB-\(UUID().uuidString.prefix(8))"
                        let udid = formatUDID(rawSerial)
                        found.append(ConnectedDevice(
                            udid: udid, name: name, productType: name, marketingName: name,
                            iosVersion: "USB Connected", buildVersion: "", connectionType: "USB",
                            serialNumber: "", modelNumber: "", regionInfo: "", ecid: "", imei: "",
                            wifiMAC: "", bluetoothMAC: "", activationState: "USB Detected (Unlock & Trust)",
                            hardwarePlatform: "Apple Silicon", color: "",
                            lastSeen: IMTConstants.isoTimestamp(), isOnline: true, devicectlIdentifier: udid
                        ))
                    }
                    if let children = item["_items"] as? [[String: Any]] { walk(children) }
                }
            }
            walk(buses)
            if !found.isEmpty { break }
        }
        return found
    }

    private func discoverViaDevicectl() -> [ConnectedDevice] {
        let tmpPath = NSTemporaryDirectory() + "imactools_devicectl_\(UUID().uuidString).json"
        defer { try? FileManager.default.removeItem(atPath: tmpPath) }

        let res = runCommand("/usr/bin/xcrun", args: ["devicectl", "list", "devices", "--json-output", tmpPath], timeoutSec: 10)
        guard res.exitCode == 0,
              let data = try? Data(contentsOf: URL(fileURLWithPath: tmpPath)),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let resultObj = root["result"] as? [String: Any],
              let devices = resultObj["devices"] as? [[String: Any]] else { return [] }

        var found: [ConnectedDevice] = []
        for d in devices {
            let hw = (d["hardwareProperties"] as? [String: Any]) ?? [:]
            let devProps = (d["deviceProperties"] as? [String: Any]) ?? [:]
            let connProps = (d["connectionProperties"] as? [String: Any]) ?? [:]
            let platform = (hw["platform"] as? String) ?? ""
            if platform != "iOS" && platform != "iPadOS" { continue }

            let udid = formatUDID((hw["udid"] as? String) ?? (d["identifier"] as? String) ?? UUID().uuidString)
            let ident = (d["identifier"] as? String) ?? udid
            let productType = (hw["productType"] as? String) ?? ""
            let marketing = (hw["marketingName"] as? String) ?? IMTConstants.marketingName(for: productType)
            let name = (devProps["name"] as? String) ?? marketing
            let iosVer = (devProps["osVersionNumber"] as? String) ?? ""
            let buildVer = (devProps["osBuildUpdate"] as? String) ?? ""
            let transport = (connProps["transportType"] as? String) ?? "USB"
            let pairing = (connProps["pairingState"] as? String) ?? "paired"
            let serial = (hw["serialNumber"] as? String) ?? ""
            let ecid = hw["ecid"].map { "\($0)" } ?? ""

            found.append(ConnectedDevice(
                udid: udid, name: name, productType: productType, marketingName: marketing,
                iosVersion: iosVer.isEmpty ? "iOS" : iosVer, buildVersion: buildVer,
                connectionType: transport.uppercased(), serialNumber: serial,
                modelNumber: "", regionInfo: "", ecid: ecid, imei: "", wifiMAC: "", bluetoothMAC: "",
                activationState: pairing == "paired" ? "Activated & Paired" : pairing.capitalized,
                hardwarePlatform: (hw["cpuType"] as? [String: Any])?["name"] as? String ?? "",
                color: "", lastSeen: IMTConstants.isoTimestamp(), isOnline: true, devicectlIdentifier: ident
            ))
        }
        return found
    }

    // MARK: - Combined Multi-Layer Discovery & Telemetry

    func discoverDevices(fastOnly: Bool = false) -> [ConnectedDevice] {
        var byKey: [String: ConnectedDevice] = [:]
        var newIDs: [String: Int] = [:]
        var newSerials: [String: String] = [:]

        for (d, devID, rawSer) in discoverViaUsbmuxd() {
            let k = normalizeUDID(d.udid)
            let isUSB = d.connectionType.uppercased() == "USB"
            if let existing = byKey[k], existing.connectionType.uppercased() == "USB", !isUSB {
                continue
            }
            byKey[k] = d
            if devID > 0 {
                newIDs[k] = devID
                newSerials[k] = rawSer
            }
        }

        cacheLock.lock()
        for (k, v) in newIDs { deviceIDCache[k] = v }
        for (k, v) in newSerials { rawSerialCache[k] = v }
        cacheLock.unlock()

        if !fastOnly && FileManager.default.fileExists(atPath: "/Applications/Xcode.app") {
            for d in discoverViaDevicectl() {
                let k = normalizeUDID(d.udid)
                if var existing = byKey[k] {
                    if existing.name == "Apple iOS Device" || existing.name == existing.marketingName { existing.name = d.name }
                    if existing.productType.isEmpty { existing.productType = d.productType }
                    if existing.marketingName == "Apple iOS Device" { existing.marketingName = d.marketingName }
                    if existing.iosVersion.contains("Connected") && !d.iosVersion.isEmpty { existing.iosVersion = d.iosVersion }
                    if existing.buildVersion.isEmpty { existing.buildVersion = d.buildVersion }
                    if existing.serialNumber.isEmpty { existing.serialNumber = d.serialNumber }
                    if existing.ecid.isEmpty { existing.ecid = d.ecid }
                    existing.devicectlIdentifier = d.devicectlIdentifier
                    byKey[k] = existing
                } else {
                    byKey[k] = d
                }
            }
        }

        if byKey.isEmpty || !fastOnly {
            for d in discoverViaIOReg() {
                let k = normalizeUDID(d.udid)
                if byKey[k] == nil { byKey[k] = d }
            }
        }

        if byKey.isEmpty && !fastOnly {
            for d in discoverViaUSBProfiler() {
                let k = normalizeUDID(d.udid)
                if byKey[k] == nil { byKey[k] = d }
            }
        }

        let sorted = byKey.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        for d in sorted { IMTStorage.shared.recordDevice(d) }
        return sorted
    }

    func fetchDeviceSummary(for device: ConnectedDevice) -> DeviceSummary {
        let key = normalizeUDID(device.udid)
        var battery = BatteryInfo()
        var storage = StorageInfo()

        cacheLock.lock()
        let cachedID = deviceIDCache[key]
        let cachedSer = rawSerialCache[key] ?? device.udid
        cacheLock.unlock()

        var enrichedDevice = device
        battery.factoryDesignCapacity = IMTConstants.factoryDesignCapacity(for: device.productType)

        if let devID = cachedID {
            let (d2, b, s) = fetchTrustedBatteryAndStorage(device: device, deviceID: devID, rawSerial: cachedSer)
            enrichedDevice = d2
            battery = b
            storage = s
        }

        if storage.totalDataCapacity == 0 {
            let tmpPath = NSTemporaryDirectory() + "imactools_details_\(UUID().uuidString).json"
            defer { try? FileManager.default.removeItem(atPath: tmpPath) }
            let res = runCommand("/usr/bin/xcrun", args: ["devicectl", "device", "info", "details", "--device", device.devicectlIdentifier, "--json-output", tmpPath], timeoutSec: 8)
            if res.exitCode == 0,
               let data = try? Data(contentsOf: URL(fileURLWithPath: tmpPath)),
               let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let result = root["result"] as? [String: Any],
               let hw = result["hardwareProperties"] as? [String: Any],
               let cap = hw["storageCapacity"] as? Int64 {
                storage.totalDiskBytes = cap
                storage.totalDataCapacity = cap
            }
        }

        return DeviceSummary(device: enrichedDevice, battery: battery, storage: storage)
    }

    // MARK: - Apps Manager

    func listApps(for device: ConnectedDevice) -> [AppRecord] {
        let tmpPath = NSTemporaryDirectory() + "imactools_apps_\(UUID().uuidString).json"
        defer { try? FileManager.default.removeItem(atPath: tmpPath) }

        let res = runCommand("/usr/bin/xcrun", args: ["devicectl", "device", "info", "apps", "--device", device.devicectlIdentifier, "--json-output", tmpPath], timeoutSec: 18)
        guard res.exitCode == 0,
              let data = try? Data(contentsOf: URL(fileURLWithPath: tmpPath)),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = root["result"] as? [String: Any],
              let apps = result["apps"] as? [[String: Any]] else { return [] }

        return apps.compactMap { app in
            guard let bundleID = app["bundleIdentifier"] as? String else { return nil }
            let name = (app["name"] as? String) ?? bundleID
            let ver = (app["version"] as? String) ?? (app["bundleVersion"] as? String) ?? "—"
            let isHidden = (app["hidden"] as? Bool) ?? false
            let appType = (app["internal"] as? Bool) == true ? "System" : (isHidden ? "System" : "User")
            return AppRecord(bundleID: bundleID, name: name, version: ver, appType: appType, path: (app["url"] as? String) ?? "")
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func installIPA(device: ConnectedDevice, ipaPath: String) -> (Bool, String) {
        let res = runCommand("/usr/bin/xcrun", args: ["devicectl", "device", "install", "app", "--device", device.devicectlIdentifier, ipaPath], timeoutSec: 120)
        return res.exitCode == 0
            ? (true, "Successfully installed \(URL(fileURLWithPath: ipaPath).lastPathComponent)")
            : (false, res.stderr.isEmpty ? "Install requires Xcode + iPhone Developer Mode enabled." : res.stderr)
    }

    func uninstallApp(device: ConnectedDevice, bundleID: String) -> (Bool, String) {
        let res = runCommand("/usr/bin/xcrun", args: ["devicectl", "device", "uninstall", "app", "--device", device.devicectlIdentifier, bundleID], timeoutSec: 45)
        return res.exitCode == 0 ? (true, "Uninstalled \(bundleID)") : (false, res.stderr.isEmpty ? "Uninstall failed." : res.stderr)
    }

    func launchApp(device: ConnectedDevice, bundleID: String) -> (Bool, String) {
        let res = runCommand("/usr/bin/xcrun", args: ["devicectl", "device", "process", "launch", "--device", device.devicectlIdentifier, bundleID], timeoutSec: 20)
        return res.exitCode == 0 ? (true, "Launched \(bundleID) on \(device.name)") : (false, res.stderr.isEmpty ? "Launch requires Developer Mode." : res.stderr)
    }

    // MARK: - Media, Photos, Files & Native ImageIO Converters

    func listDirectory(at url: URL) -> [AFCEntry] {
        IMTConstants.ensureDirectories()
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return urls.map { item in
            let vals = try? item.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey])
            let isDir = vals?.isDirectory ?? false
            let size = Int64(vals?.fileSize ?? 0)
            let mod = vals?.contentModificationDate.map { IMTConstants.isoTimestamp($0) } ?? "—"
            let ext = item.pathExtension.lowercased()
            let cat: String
            if isDir { cat = "Folder" }
            else if ["jpg", "jpeg", "png", "heic", "heif", "webp", "gif", "tiff"].contains(ext) { cat = "Photos" }
            else if ["mp4", "mov", "m4v", "mkv"].contains(ext) { cat = "Videos" }
            else if ["m4r"].contains(ext) { cat = "Ringtones" }
            else if ["mp3", "m4a", "wav", "aiff", "flac", "aac"].contains(ext) { cat = "Music" }
            else if ["pdf", "epub"].contains(ext) { cat = "Books" }
            else { cat = "Other" }
            return AFCEntry(name: item.lastPathComponent, fullPath: item.path, isDirectory: isDir, sizeBytes: size, modified: mod, category: cat)
        }.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    func convertImages(urls: [URL], toFormat: String, quality: Double = 0.88) -> (Int, URL?, String) {
        IMTConstants.ensureDirectories()
        let utType: CFString = (toFormat == "png") ? (UTType.png.identifier as CFString) : (UTType.jpeg.identifier as CFString)
        let ext = (toFormat == "png") ? "png" : "jpg"
        var converted = 0
        var lastURL: URL?

        for src in urls {
            guard let imgSrc = CGImageSourceCreateWithURL(src as CFURL, nil),
                  let cgImg = CGImageSourceCreateImageAtIndex(imgSrc, 0, nil) else { continue }
            let base = src.deletingPathExtension().lastPathComponent
            let suffix = quality < 0.8 ? "_compressed" : "_converted"
            let outURL = IMTConstants.exportsDir.appendingPathComponent("\(base)\(suffix).\(ext)")
            guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, utType, 1, nil) else { continue }
            let opts: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
            CGImageDestinationAddImage(dest, cgImg, opts as CFDictionary)
            if CGImageDestinationFinalize(dest) { converted += 1; lastURL = outURL }
        }
        return (converted, lastURL, converted > 0 ? "Converted \(converted) image(s) to .\(ext) in ~/iMacTools Exports" : "Image conversion failed.")
    }

    func makeRingtone(sourceURL: URL) -> (Bool, URL?, String) {
        IMTConstants.ensureDirectories()
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let outURL = IMTConstants.exportsDir.appendingPathComponent("\(baseName)_Ringtone.m4r")
        try? FileManager.default.removeItem(at: outURL)

        let res = runCommand("/usr/bin/afconvert", args: [
            "-f", "m4af", "-d", "aac", "-b", "256000", sourceURL.path, outURL.path
        ], timeoutSec: 60)

        return (res.exitCode == 0 && FileManager.default.fileExists(atPath: outURL.path))
            ? (true, outURL, "Created iPhone ringtone: \(outURL.lastPathComponent)")
            : (false, nil, res.stderr.isEmpty ? "Audio conversion failed." : res.stderr)
    }

    func convertAudioToM4A(sourceURL: URL) -> (Bool, URL?, String) {
        IMTConstants.ensureDirectories()
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let outURL = IMTConstants.exportsDir.appendingPathComponent("\(baseName)_AAC.m4a")
        try? FileManager.default.removeItem(at: outURL)

        let res = runCommand("/usr/bin/afconvert", args: [
            "-f", "m4af", "-d", "aac", "-b", "256000", sourceURL.path, outURL.path
        ], timeoutSec: 60)

        return (res.exitCode == 0 && FileManager.default.fileExists(atPath: outURL.path))
            ? (true, outURL, "Converted audio to AAC: \(outURL.lastPathComponent)")
            : (false, nil, res.stderr.isEmpty ? "Audio conversion failed." : res.stderr)
    }

    // MARK: - Smart Flash: IPSW Inspector & SHA-256

    func inspectIPSW(at url: URL) -> (Bool, IPSWInfo?, String) {
        let size = Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        let manifestRes = runCommand("/usr/bin/unzip", args: ["-p", url.path, "BuildManifest.plist"], timeoutSec: 20)
        var version = "Unknown"
        var build = "Unknown"
        var types: [String] = []

        if manifestRes.exitCode == 0, let data = manifestRes.stdout.data(using: .utf8),
           let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] {
            version = (plist["ProductVersion"] as? String) ?? "Unknown"
            build = (plist["ProductBuildVersion"] as? String) ?? "Unknown"
            types = (plist["SupportedProductTypes"] as? [String]) ?? []
        }

        let shaRes = runCommand("/usr/bin/shasum", args: ["-a", "256", url.path], timeoutSec: 60)
        let sha = shaRes.stdout.components(separatedBy: .whitespaces).first ?? "Unavailable"

        let info = IPSWInfo(fileName: url.lastPathComponent, fileSizeBytes: size, productVersion: version, buildVersion: build, supportedTypes: types, sha256: sha)
        return (true, info, "Verified IPSW: iOS \(version) (\(build))")
    }

    // MARK: - Backup & Restore

    func scanMobileSyncBackups() -> [BackupRecord] {
        let fm = FileManager.default
        let base = IMTConstants.mobileSyncBackupsDir
        guard let dirs = try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { return [] }

        var records: [BackupRecord] = []
        for dir in dirs {
            let infoPlist = dir.appendingPathComponent("Info.plist")
            guard fm.fileExists(atPath: infoPlist.path),
                  let data = try? Data(contentsOf: infoPlist),
                  let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else { continue }
            let devName = (plist["Device Name"] as? String) ?? dir.lastPathComponent
            let iosVer = (plist["Product Version"] as? String) ?? "iOS"
            let udid = (plist["Unique Identifier"] as? String) ?? dir.lastPathComponent
            let lastDate = (plist["Last Backup Date"] as? Date).map { IMTConstants.isoTimestamp($0) } ?? "—"
            records.append(BackupRecord(id: "mobilesync-\(udid)", udid: udid, deviceName: devName, iosVersion: iosVer, path: dir.path, sizeBytes: 0, createdAt: lastDate, status: "Finder Full Backup"))
        }
        return records
    }

    func createBackupSnapshot(for device: ConnectedDevice) -> (Bool, BackupRecord?, String) {
        IMTConstants.ensureDirectories()
        let safeName = device.name.replacingOccurrences(of: "/", with: "-")
        let stamp = IMTConstants.isoTimestamp().replacingOccurrences(of: ":", with: "-").replacingOccurrences(of: " ", with: "_")
        let folder = IMTConstants.backupsDir.appendingPathComponent("\(safeName)_\(stamp)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let summary = fetchDeviceSummary(for: device)
            let report = VerificationReport.build(from: summary)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(summary)
            try data.write(to: folder.appendingPathComponent("DeviceManifest.json"))
            try report.toHTML().write(to: folder.appendingPathComponent("VerificationReport.html"), atomically: true, encoding: .utf8)

            let sizeBytes = Int64(data.count + report.toHTML().utf8.count)
            let rec = BackupRecord(id: UUID().uuidString, udid: device.udid, deviceName: device.name, iosVersion: device.iosVersion, path: folder.path, sizeBytes: sizeBytes, createdAt: IMTConstants.isoTimestamp(), status: "iMacTools Snapshot")
            IMTStorage.shared.addBackupRecord(rec)
            return (true, rec, "Backup snapshot saved to \(folder.lastPathComponent)")
        } catch {
            return (false, nil, "Backup failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Toolbox Utilities

    func rebootDevice(_ device: ConnectedDevice) -> (Bool, String) {
        let res = runCommand("/usr/bin/xcrun", args: ["devicectl", "device", "reboot", "--device", device.devicectlIdentifier], timeoutSec: 15)
        return res.exitCode == 0 ? (true, "Reboot command sent to \(device.name).") : (false, res.stderr.isEmpty ? "Reboot requires USB pairing & Developer Mode." : res.stderr)
    }

    func createVirtualLocationGPX(name: String, lat: Double, lon: Double) -> (Bool, URL?, String) {
        IMTConstants.ensureDirectories()
        let safe = name.isEmpty ? "VirtualLocation" : name.replacingOccurrences(of: " ", with: "_")
        let outURL = IMTConstants.exportsDir.appendingPathComponent("\(safe).gpx")
        let gpx = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gpx version="1.1" creator="iMacTools">
          <wpt lat="\(lat)" lon="\(lon)">
            <name>\(name)</name>
          </wpt>
        </gpx>
        """
        do {
            try gpx.write(to: outURL, atomically: true, encoding: .utf8)
            return (true, outURL, "Saved Virtual Location GPX (\(lat), \(lon)) to \(outURL.lastPathComponent)")
        } catch {
            return (false, nil, error.localizedDescription)
        }
    }

    func cleanTempCaches() -> String {
        let tmp = NSTemporaryDirectory()
        var removed = 0
        if let items = try? FileManager.default.contentsOfDirectory(atPath: tmp) {
            for item in items where item.hasPrefix("imactools_") {
                try? FileManager.default.removeItem(atPath: (tmp as NSString).appendingPathComponent(item))
                removed += 1
            }
        }
        return "Cleaned \(removed) temporary iMacTools cache file(s)."
    }

    // MARK: - Live Native Syslog Streamer

    func startSyslogStream(onLine: @escaping (String) -> Void, onStopped: @escaping () -> Void) {
        stopSyslogStream()
        syslogLock.lock()
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        proc.arguments = [
            "stream", "--style", "compact", "--predicate",
            "process == \"usbmuxd\" OR process == \"AMPDevicesAgent\" OR process == \"AMPDeviceDiscoveryAgent\" OR subsystem CONTAINS \"MobileDevice\""
        ]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        syslogProcess = proc
        syslogLock.unlock()

        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                DispatchQueue.main.async { onStopped() }
                return
            }
            if let text = String(data: data, encoding: .utf8), !text.isEmpty {
                DispatchQueue.main.async { onLine(text) }
            }
        }

        proc.terminationHandler = { _ in
            pipe.fileHandleForReading.readabilityHandler = nil
            DispatchQueue.main.async { onStopped() }
        }

        do { try proc.run() } catch {
            DispatchQueue.main.async {
                onLine("[iMacTools] Failed to start native log stream: \(error.localizedDescription)\n")
                onStopped()
            }
        }
    }

    func stopSyslogStream() {
        syslogLock.lock()
        let proc = syslogProcess
        syslogProcess = nil
        syslogLock.unlock()
        if let p = proc, p.isRunning { p.terminate() }
    }
}
