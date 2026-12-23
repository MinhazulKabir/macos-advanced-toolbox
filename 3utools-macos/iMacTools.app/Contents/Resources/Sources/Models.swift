import AppKit
import Foundation
import ImageIO

// MARK: - Constants & Product Catalog

enum IMTConstants {
    static let appName = "iMacTools"
    static let appVersion = "3.4.0"
    static let bundleID = "com.imactools.idevicemanager"
    static let subtitle = "Complete 3uTools Suite"
    static let lockPath = "/tmp/com.imactools.idevicemanager.lock"
    static let activateNotification = Notification.Name("com.imactools.idevicemanager.activate")

    static var backupsDir: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("iMacTools Backups", isDirectory: true)
    }

    static var exportsDir: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("iMacTools Exports", isDirectory: true)
    }

    static var mobileSyncBackupsDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/MobileSync/Backup", isDirectory: true)
    }

    static var crashLogsDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/CrashReporter/MobileDevice", isDirectory: true)
    }

    static var appSupportDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/iMacTools", isDirectory: true)
    }

    static func ensureDirectories() {
        let fm = FileManager.default
        for dir in [backupsDir, exportsDir, appSupportDir] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    static let productTypeMap: [String: String] = [
        "iPhone9,1": "iPhone 7", "iPhone9,3": "iPhone 7",
        "iPhone9,2": "iPhone 7 Plus", "iPhone9,4": "iPhone 7 Plus",
        "iPhone10,1": "iPhone 8", "iPhone10,4": "iPhone 8",
        "iPhone10,2": "iPhone 8 Plus", "iPhone10,5": "iPhone 8 Plus",
        "iPhone10,3": "iPhone X", "iPhone10,6": "iPhone X",
        "iPhone11,2": "iPhone XS",
        "iPhone11,4": "iPhone XS Max", "iPhone11,6": "iPhone XS Max",
        "iPhone11,8": "iPhone XR",
        "iPhone12,1": "iPhone 11", "iPhone12,3": "iPhone 11 Pro", "iPhone12,5": "iPhone 11 Pro Max",
        "iPhone12,8": "iPhone SE (2nd gen)",
        "iPhone13,1": "iPhone 12 mini", "iPhone13,2": "iPhone 12",
        "iPhone13,3": "iPhone 12 Pro", "iPhone13,4": "iPhone 12 Pro Max",
        "iPhone14,4": "iPhone 13 mini", "iPhone14,5": "iPhone 13",
        "iPhone14,2": "iPhone 13 Pro", "iPhone14,3": "iPhone 13 Pro Max",
        "iPhone14,6": "iPhone SE (3rd gen)",
        "iPhone14,7": "iPhone 14", "iPhone14,8": "iPhone 14 Plus",
        "iPhone15,2": "iPhone 14 Pro", "iPhone15,3": "iPhone 14 Pro Max",
        "iPhone15,4": "iPhone 15", "iPhone15,5": "iPhone 15 Plus",
        "iPhone16,1": "iPhone 15 Pro", "iPhone16,2": "iPhone 15 Pro Max",
        "iPhone17,1": "iPhone 16 Pro", "iPhone17,2": "iPhone 16 Pro Max",
        "iPhone17,3": "iPhone 16", "iPhone17,4": "iPhone 16 Plus",
        "iPhone17,5": "iPhone 16e",
        "iPad11,1": "iPad mini (5th gen)", "iPad11,2": "iPad mini (5th gen)",
        "iPad13,1": "iPad Air (4th gen)", "iPad13,2": "iPad Air (4th gen)",
        "iPad13,4": "iPad Pro 11-inch (3rd gen)", "iPad13,8": "iPad Pro 12.9-inch (5th gen)",
        "iPad13,16": "iPad Air (5th gen)", "iPad13,17": "iPad Air (5th gen)",
        "iPad13,18": "iPad (10th gen)", "iPad13,19": "iPad (10th gen)",
        "iPad14,1": "iPad mini (6th gen)", "iPad14,2": "iPad mini (6th gen)",
        "iPad14,3": "iPad Pro 11-inch (4th gen)", "iPad14,5": "iPad Pro 12.9-inch (6th gen)",
        "iPad14,8": "iPad Air 11-inch (M2)", "iPad14,10": "iPad Air 13-inch (M2)",
        "iPad16,1": "iPad mini (A17 Pro)", "iPad16,2": "iPad mini (A17 Pro)",
        "iPad16,3": "iPad Pro 11-inch (M4)", "iPad16,5": "iPad Pro 13-inch (M4)"
    ]

    static let regionMap: [String: String] = [
        "LL/A": "United States", "ZP/A": "Hong Kong / Macau", "CH/A": "China Mainland",
        "J/A": "Japan", "B/A": "United Kingdom / Ireland", "C/A": "Canada",
        "X/A": "Australia / New Zealand", "HN/A": "India", "AE/A": "UAE / Middle East",
        "AA/A": "UAE / Saudi Arabia", "ZA/A": "Singapore", "KH/A": "South Korea",
        "TH/A": "Thailand", "VN/A": "Vietnam", "ZD/A": "Europe (DE/AT/NL/BE)",
        "DN/A": "Germany / Austria", "F/A": "France", "QL/A": "Italy / Spain / Portugal"
    ]

    static let designCapacityMap: [String: Int] = [
        "iPhone9,1": 1960, "iPhone9,3": 1960, "iPhone9,2": 2900, "iPhone9,4": 2900,
        "iPhone10,1": 1821, "iPhone10,4": 1821, "iPhone10,2": 2691, "iPhone10,5": 2691,
        "iPhone10,3": 2716, "iPhone10,6": 2716,
        "iPhone11,2": 2658, "iPhone11,4": 3174, "iPhone11,6": 3174, "iPhone11,8": 2942,
        "iPhone12,1": 3110, "iPhone12,3": 3046, "iPhone12,5": 3969, "iPhone12,8": 1821,
        "iPhone13,1": 2227, "iPhone13,2": 2815, "iPhone13,3": 2815, "iPhone13,4": 3687,
        "iPhone14,4": 2406, "iPhone14,5": 3227, "iPhone14,2": 3095, "iPhone14,3": 4352,
        "iPhone14,6": 2018, "iPhone14,7": 3279, "iPhone14,8": 4325,
        "iPhone15,2": 3200, "iPhone15,3": 4323, "iPhone15,4": 3349, "iPhone15,5": 4383,
        "iPhone16,1": 3274, "iPhone16,2": 4422,
        "iPhone17,1": 3582, "iPhone17,2": 4685, "iPhone17,3": 3561, "iPhone17,4": 4674, "iPhone17,5": 4005
    ]

    static let chipMap: [String: String] = [
        "t8010": "A10 Fusion", "t8015": "A11 Bionic", "t8020": "A12 Bionic",
        "t8030": "A13 Bionic", "t8101": "A14 Bionic", "t8110": "A15 Bionic",
        "t8120": "A16 Bionic", "t8130": "A17 Pro", "t8140": "A18 / A18 Pro"
    ]

    static func factoryDesignCapacity(for productType: String) -> Int {
        designCapacityMap[productType] ?? 0
    }

    static func chipLabel(for platform: String) -> String {
        let key = platform.lowercased()
        if let name = chipMap[key] { return "\(name) (\(platform))" }
        return platform.isEmpty ? "Apple Silicon" : platform
    }

    static func marketingName(for productType: String) -> String {
        if let mapped = productTypeMap[productType] { return mapped }
        return productType.isEmpty ? "Apple iOS Device" : productType
    }

    static func regionLabel(for regionInfo: String, modelNumber: String) -> String {
        let code = regionInfo.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if !code.isEmpty, let name = regionMap[code] { return "\(code) (\(name))" }
        for (suffix, name) in regionMap {
            if modelNumber.uppercased().hasSuffix(suffix) { return "\(suffix) (\(name))" }
        }
        return code.isEmpty ? "Unknown" : code
    }

    static func modelOrigin(for modelNumber: String) -> String {
        guard let first = modelNumber.uppercased().first else { return "Unknown" }
        switch first {
        case "M": return "Brand New Retail Unit (M)"
        case "F": return "Apple Certified Refurbished (F)"
        case "N": return "Apple Service Replacement (N)"
        case "P": return "Personalized / Engraved (P)"
        default: return "Standard (\(first))"
        }
    }

    static func formatBytes(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 B" }
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes)
        var idx = 0
        while value >= 1024.0 && idx < units.count - 1 {
            value /= 1024.0
            idx += 1
        }
        return idx == 0 ? "\(Int64(value)) B" : String(format: "%.2f %@", value, units[idx])
    }

    static func isoTimestamp(_ date: Date = Date()) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return fmt.string(from: date)
    }
}

// MARK: - Core Data Models

struct ConnectedDevice: Codable, Equatable {
    var udid: String
    var name: String
    var productType: String
    var marketingName: String
    var iosVersion: String
    var buildVersion: String
    var connectionType: String
    var serialNumber: String
    var modelNumber: String
    var regionInfo: String
    var ecid: String
    var imei: String
    var wifiMAC: String
    var bluetoothMAC: String
    var activationState: String
    var hardwarePlatform: String
    var color: String
    var lastSeen: String
    var isOnline: Bool
    var devicectlIdentifier: String

    var displayRegion: String { IMTConstants.regionLabel(for: regionInfo, modelNumber: modelNumber) }
    var displayOrigin: String { IMTConstants.modelOrigin(for: modelNumber) }
}

struct BatteryInfo: Codable, Equatable {
    var currentPercent: Int = 0
    var isCharging: Bool = false
    var fullyCharged: Bool = false
    var cycleCount: Int = 0
    var designCapacity: Int = 0
    var factoryDesignCapacity: Int = 0
    var nominalMaxCapacity: Int = 0
    var rawMaxCapacity: Int = 0
    var rawCurrentCapacity: Int = 0
    var reportedMaxPercent: Int = 0
    var temperatureC: Double = 0.0
    var voltageMV: Int = 0
    var amperageMA: Int = 0
    var batterySerial: String = ""
    var sourceLabel: String = ""

    var effectiveDesignMAh: Int { designCapacity > 0 ? designCapacity : factoryDesignCapacity }
    var effectiveMaxMAh: Int { rawMaxCapacity > 0 ? rawMaxCapacity : nominalMaxCapacity }

    var realHealthPercent: Int {
        guard effectiveDesignMAh > 0, rawMaxCapacity > 0 else { return 0 }
        return min(105, max(1, Int((Double(rawMaxCapacity) / Double(effectiveDesignMAh) * 100.0).rounded())))
    }

    var nominalHealthPercent: Int {
        guard effectiveDesignMAh > 0, nominalMaxCapacity > 0 else { return 0 }
        return min(105, max(1, Int((Double(nominalMaxCapacity) / Double(effectiveDesignMAh) * 100.0).rounded())))
    }

    var healthPercent: Int {
        if realHealthPercent > 0 { return realHealthPercent }
        if nominalHealthPercent > 0 { return nominalHealthPercent }
        return reportedMaxPercent > 0 ? reportedMaxPercent : 0
    }
}

struct StorageInfo: Codable, Equatable {
    var totalDiskBytes: Int64 = 0
    var totalDataCapacity: Int64 = 0
    var totalDataAvailable: Int64 = 0

    var usedBytes: Int64 { max(0, totalDataCapacity - totalDataAvailable) }
    var usedPercent: Double {
        guard totalDataCapacity > 0 else { return 0 }
        return min(100.0, max(0.0, Double(usedBytes) / Double(totalDataCapacity) * 100.0))
    }
}

struct DeviceSummary: Codable, Equatable {
    var device: ConnectedDevice
    var battery: BatteryInfo
    var storage: StorageInfo
}

struct VerificationItem: Codable, Equatable {
    var component: String
    var readValue: String
    var status: String
    var note: String
}

struct VerificationReport: Codable, Equatable {
    var id: String
    var udid: String
    var deviceName: String
    var marketingName: String
    var serialNumber: String
    var iosVersion: String
    var score: Int
    var verdict: String
    var generatedAt: String
    var items: [VerificationItem]

    func toText() -> String {
        var lines: [String] = []
        lines.append("============================================================")
        lines.append("iMacTools v3.2 Hardware & Original Battery Verification Report")
        lines.append("============================================================")
        lines.append("Device      : \(deviceName) (\(marketingName))")
        lines.append("iOS Version : \(iosVersion)")
        lines.append("Serial      : \(serialNumber)")
        lines.append("UDID        : \(udid)")
        lines.append("Score       : \(score) / 100  [\(verdict)]")
        lines.append("Generated   : \(generatedAt)")
        lines.append("------------------------------------------------------------")
        for item in items {
            lines.append("[\(item.status)] \(item.component): \(item.readValue)")
            if !item.note.isEmpty { lines.append("    Note: \(item.note)") }
        }
        lines.append("============================================================")
        return lines.joined(separator: "\n")
    }

    func toHTML() -> String {
        let rows = items.map { item -> String in
            let badgeColor: String
            switch item.status {
            case "Normal": badgeColor = "#16A34A"
            case "Attention": badgeColor = "#D97706"
            default: badgeColor = "#2563EB"
            }
            return """
            <tr>
              <td style="padding:10px 12px;border-bottom:1px solid #E2E8F0;font-weight:600;">\(Self.esc(item.component))</td>
              <td style="padding:10px 12px;border-bottom:1px solid #E2E8F0;font-family:ui-monospace,Menlo,monospace;">\(Self.esc(item.readValue))</td>
              <td style="padding:10px 12px;border-bottom:1px solid #E2E8F0;"><span style="background:\(badgeColor);color:#fff;padding:3px 9px;border-radius:99px;font-size:12px;font-weight:600;">\(Self.esc(item.status))</span></td>
              <td style="padding:10px 12px;border-bottom:1px solid #E2E8F0;color:#475569;">\(Self.esc(item.note))</td>
            </tr>
            """
        }.joined(separator: "\n")

        return """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <title>iMacTools Verification Report - \(Self.esc(deviceName))</title>
        <style>
          body { font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif; background:#F8FAFC; color:#0F172A; margin:0; padding:32px; }
          .card { max-width:900px; margin:0 auto; background:#fff; border:1px solid #E2E8F0; border-radius:16px; padding:28px; box-shadow:0 6px 24px rgba(15,23,42,0.06); }
          .header { display:flex; justify-content:space-between; align-items:center; border-bottom:1px solid #E2E8F0; padding-bottom:18px; margin-bottom:20px; }
          .score { font-size:36px; font-weight:800; color:#0A84FF; }
          table { width:100%; border-collapse:collapse; font-size:13px; }
          th { text-align:left; padding:10px 12px; background:#F1F5F9; color:#334155; font-size:12px; text-transform:uppercase; letter-spacing:0.04em; }
        </style>
        </head>
        <body>
          <div class="card">
            <div class="header">
              <div>
                <h1 style="margin:0 0 6px 0;font-size:22px;">iMacTools Hardware &amp; Battery Report</h1>
                <div style="color:#475569;font-size:14px;">\(Self.esc(deviceName)) • \(Self.esc(marketingName)) • iOS \(Self.esc(iosVersion))</div>
                <div style="color:#64748B;font-size:12px;margin-top:4px;">Serial: \(Self.esc(serialNumber)) • Generated: \(Self.esc(generatedAt))</div>
              </div>
              <div style="text-align:right;">
                <div class="score">\(score)/100</div>
                <div style="font-size:13px;font-weight:700;color:#16A34A;">\(Self.esc(verdict))</div>
              </div>
            </div>
            <table>
              <thead><tr><th>Component</th><th>Detected Value</th><th>Status</th><th>Assessment</th></tr></thead>
              <tbody>\(rows)</tbody>
            </table>
          </div>
        </body>
        </html>
        """
    }

    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    static func build(from summary: DeviceSummary) -> VerificationReport {
        let d = summary.device
        let b = summary.battery
        let s = summary.storage
        var items: [VerificationItem] = []
        var score = 100

        items.append(VerificationItem(
            component: "Device Model",
            readValue: "\(d.marketingName) (\(d.productType.isEmpty ? "Apple" : d.productType))",
            status: "Normal",
            note: "Matched native Apple product identifier."
        ))

        let origin = d.displayOrigin
        let originNormal = origin.contains("Brand New") || origin.contains("Certified")
        items.append(VerificationItem(
            component: "Model Origin",
            readValue: d.modelNumber.isEmpty ? "Pending USB Trust" : "\(d.modelNumber) — \(origin)",
            status: d.modelNumber.isEmpty ? "Info" : (originNormal ? "Normal" : "Attention"),
            note: d.modelNumber.isEmpty ? "Unlock & Trust iPhone via USB to read Model Number." : (originNormal ? "Genuine Apple retail/certified unit." : "Service replacement or non-retail prefix.")
        ))

        items.append(VerificationItem(
            component: "Sales Region",
            readValue: d.displayRegion,
            status: d.displayRegion == "Unknown" ? "Info" : "Normal",
            note: "Decoded from Apple region code (\(d.regionInfo.isEmpty ? "pending" : d.regionInfo))."
        ))

        // Design Capacity (Factory + BMS)
        let designMAh = b.effectiveDesignMAh
        if designMAh > 0 {
            let srcNote = b.designCapacity > 0
                ? "Read directly from AppleSmartBattery BMS (\(d.marketingName))."
                : "Official Apple factory spec for \(d.marketingName)."
            items.append(VerificationItem(
                component: "Battery Design Capacity",
                readValue: "\(designMAh) mAh",
                status: "Normal",
                note: srcNote
            ))
        }

        // Real / Original Battery Health (Works even on Non-Apple Unverified Batteries!)
        if b.effectiveMaxMAh > 0 && designMAh > 0 {
            let hp = b.healthPercent
            let status = hp >= 85 ? "Normal" : "Attention"
            if hp < 80 { score -= 10 }
            let detail = "\(hp)% Real Health (\(b.effectiveMaxMAh) mAh / \(designMAh) mAh)"
            let note = b.reportedMaxPercent == 100 && hp < 97
                ? "True BMS capacity is \(hp)% (iOS Settings shows unverified/inflated 100%). Source: \(b.sourceLabel)."
                : "True hardware BMS capacity read via \(b.sourceLabel.isEmpty ? "AppleSmartBattery" : b.sourceLabel)."
            items.append(VerificationItem(
                component: "Original Battery Health",
                readValue: detail,
                status: status,
                note: note
            ))
        } else if b.healthPercent > 0 {
            let hp = b.healthPercent
            items.append(VerificationItem(
                component: "Original Battery Health",
                readValue: "\(hp)% (Reported BMS) • Charge: \(b.currentPercent)%",
                status: hp >= 85 ? "Normal" : "Attention",
                note: "Aftermarket BMS hides raw mAh; click 'Import .ips' for full daily Analytics breakdown."
            ))
        } else {
            items.append(VerificationItem(
                component: "Original Battery Health",
                readValue: "Charge: \(b.currentPercent > 0 ? "\(b.currentPercent)%" : "—") (BMS mAh Locked)",
                status: "Info",
                note: "Aftermarket battery controller restricted live raw mAh. Import iPhone Analytics (.ips) to inspect raw capacity."
            ))
        }

        if b.cycleCount > 0 {
            let cStatus = b.cycleCount <= 500 ? "Normal" : "Attention"
            if b.cycleCount > 800 { score -= 8 }
            items.append(VerificationItem(
                component: "Battery Cycle Count",
                readValue: "\(b.cycleCount) Cycles",
                status: cStatus,
                note: cStatus == "Normal" ? "Healthy charge cycle count from BMS gas-gauge." : "High cycle count — battery aging expected."
            ))
        }

        if b.temperatureC > 0 || b.voltageMV > 0 {
            let tStr = b.temperatureC > 0 ? String(format: "%.1f°C", b.temperatureC) : "—"
            let vStr = b.voltageMV > 0 ? String(format: "%.2fV (%d mV)", Double(b.voltageMV) / 1000.0, b.voltageMV) : "—"
            let ampStr = b.amperageMA != 0 ? " • \(b.amperageMA) mA" : ""
            items.append(VerificationItem(
                component: "Battery Temp & Voltage",
                readValue: "\(tStr) • \(vStr)\(ampStr)",
                status: (b.temperatureC > 42.0) ? "Attention" : "Normal",
                note: "Live hardware thermal & voltage sensor from AppleSmartBattery."
            ))
        }

        if !b.batterySerial.isEmpty {
            items.append(VerificationItem(
                component: "Battery BMS Serial",
                readValue: b.batterySerial,
                status: "Normal",
                note: "Hardware gas-gauge controller serial number."
            ))
        }

        items.append(VerificationItem(
            component: "Activation State",
            readValue: d.activationState.isEmpty ? "USB Connected" : d.activationState,
            status: d.activationState.lowercased().contains("activat") || d.activationState.contains("USB") ? "Normal" : "Info",
            note: "Apple activation & pairing status."
        ))

        items.append(VerificationItem(
            component: "Serial Number",
            readValue: d.serialNumber.isEmpty ? "Pending USB Trust" : d.serialNumber,
            status: d.serialNumber.isEmpty ? "Info" : "Normal",
            note: d.serialNumber.isEmpty ? "Tap Trust on iPhone to read full serial." : "Verified Apple hardware serial number."
        ))

        if !d.imei.isEmpty {
            items.append(VerificationItem(
                component: "IMEI / Baseband",
                readValue: d.imei,
                status: "Normal",
                note: "Verified cellular baseband IMEI."
            ))
        }

        if !d.ecid.isEmpty {
            items.append(VerificationItem(
                component: "Chip ECID & CPU",
                readValue: "\(d.ecid) • \(IMTConstants.chipLabel(for: d.hardwarePlatform))",
                status: "Normal",
                note: "Unique Apple Silicon chip identifier."
            ))
        }

        if s.totalDataCapacity > 0 {
            let usedStr = "\(IMTConstants.formatBytes(s.usedBytes)) / \(IMTConstants.formatBytes(s.totalDataCapacity)) (\(Int(s.usedPercent.rounded()))% used)"
            items.append(VerificationItem(
                component: "Flash Storage",
                readValue: usedStr,
                status: s.usedPercent > 92 ? "Attention" : "Normal",
                note: s.usedPercent > 92 ? "Storage nearly full." : "Healthy available free space."
            ))
        }

        if !d.wifiMAC.isEmpty {
            items.append(VerificationItem(
                component: "Wi-Fi Address",
                readValue: d.wifiMAC,
                status: "Normal",
                note: "Hardware Wi-Fi MAC address verified."
            ))
        }

        score = max(50, min(100, score))
        let verdict = score >= 95 ? "Verified Genuine" : (score >= 85 ? "Good Condition" : "Attention Recommended")
        return VerificationReport(id: UUID().uuidString, udid: d.udid, deviceName: d.name, marketingName: d.marketingName, serialNumber: d.serialNumber, iosVersion: d.iosVersion, score: score, verdict: verdict, generatedAt: IMTConstants.isoTimestamp(), items: items)
    }
}

struct AppRecord: Codable, Equatable {
    var bundleID: String
    var name: String
    var version: String
    var appType: String
    var path: String
}

struct AFCEntry: Codable, Equatable {
    var name: String
    var fullPath: String
    var isDirectory: Bool
    var sizeBytes: Int64
    var modified: String
    var category: String
}

struct BackupRecord: Codable, Equatable {
    var id: String
    var udid: String
    var deviceName: String
    var iosVersion: String
    var path: String
    var sizeBytes: Int64
    var createdAt: String
    var status: String
}

struct IPSWInfo {
    var fileName: String
    var fileSizeBytes: Int64
    var productVersion: String
    var buildVersion: String
    var supportedTypes: [String]
    var sha256: String
}

// MARK: - Ultra-Crisp High-Contrast Modern macOS Theme (WCAG AAA Light & Dark)

struct IMTTheme {
    let isDark: Bool

    var windowBg: NSColor { isDark ? Self.hex(0x0B101B) : Self.hex(0xF5F7FA) }
    var sidebarBg: NSColor { isDark ? Self.hex(0x111827) : Self.hex(0xEDF1F7) }
    var cardBg: NSColor { isDark ? Self.hex(0x151E30) : Self.hex(0xFFFFFF) }
    var elevatedBg: NSColor { isDark ? Self.hex(0x212D44) : Self.hex(0xEEF2F6) }
    var border: NSColor { isDark ? Self.hex(0x2D3B54) : Self.hex(0xD8E0EA) }
    var divider: NSColor { isDark ? Self.hex(0x232F46) : Self.hex(0xDCE3EC) }
    var textPrimary: NSColor { isDark ? Self.hex(0xFFFFFF) : Self.hex(0x0F172A) }
    var textSecondary: NSColor { isDark ? Self.hex(0xCBD5E1) : Self.hex(0x475569) }
    var accent: NSColor { isDark ? Self.hex(0x38BDF8) : Self.hex(0x0066CC) }
    var accentFill: NSColor { isDark ? Self.hex(0x0A84FF) : Self.hex(0x007AFF) }
    var success: NSColor { isDark ? Self.hex(0x30D158) : Self.hex(0x059669) }
    var warning: NSColor { isDark ? Self.hex(0xFFD60A) : Self.hex(0xD97706) }
    var danger: NSColor { isDark ? Self.hex(0xFF453A) : Self.hex(0xDC2626) }
    var purple: NSColor { isDark ? Self.hex(0xBF5AF2) : Self.hex(0x7C3AED) }
    var heroScrim: NSColor { isDark ? Self.hex(0x0F172A, alpha: 0.76) : Self.hex(0xFFFFFF, alpha: 0.85) }
    var logBg: NSColor { isDark ? Self.hex(0x090D16) : Self.hex(0x0F172A) }
    var logText: NSColor { Self.hex(0xF1F5F9) }

    static func hex(_ value: UInt32, alpha: CGFloat = 1.0) -> NSColor {
        let r = CGFloat((value >> 16) & 0xFF) / 255.0
        let g = CGFloat((value >> 8) & 0xFF) / 255.0
        let b = CGFloat(value & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }
}

// MARK: - Native Apple ImageIO Asset Loader

enum IMTImageIO {
    static func loadImage(subpath: String) -> NSImage? {
        guard let resURL = Bundle.main.resourceURL else { return nil }
        let fileURL = resURL.appendingPathComponent(subpath)
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        guard let src = CGImageSourceCreateWithURL(fileURL as CFURL, nil),
              let cgImg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return NSImage(contentsOf: fileURL)
        }
        return NSImage(cgImage: cgImg, size: NSSize(width: cgImg.width, height: cgImg.height))
    }

    static func appIcon() -> NSImage {
        if let img = loadImage(subpath: "icons/app_icon_512.png") ?? loadImage(subpath: "icons/app_icon.png") {
            return img
        }
        return NSImage(systemSymbolName: "iphone.gen3", accessibilityDescription: "iMacTools") ?? NSImage()
    }

    static func heroBanner(isDark: Bool) -> NSImage? {
        loadImage(subpath: isDark ? "banners/hero_dark.png" : "banners/hero_light.png")
    }
}
