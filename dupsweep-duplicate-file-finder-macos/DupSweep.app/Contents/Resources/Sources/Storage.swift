import Foundation

// MARK: - Persistent Store (Settings, Restore History, Scan Sessions)

final class DSStore {
    static let shared = DSStore()

    private let lock = NSLock()
    private let supportDir: URL
    private let settingsURL: URL
    private let historyURL: URL
    private let sessionsDir: URL

    private var settings: DSSettings
    private var history: [HistoryRecord]

    private init() {
        let appSup = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        supportDir = appSup.appendingPathComponent(DSConstants.appName, isDirectory: true)
        settingsURL = supportDir.appendingPathComponent("settings.json")
        historyURL = supportDir.appendingPathComponent("history.json")
        sessionsDir = supportDir.appendingPathComponent("sessions", isDirectory: true)

        try? FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: sessionsDir, withIntermediateDirectories: true)

        if let data = try? Data(contentsOf: settingsURL),
           let decoded = try? JSONDecoder().decode(DSSettings.self, from: data) {
            settings = decoded
        } else {
            settings = DSSettings()
        }

        if let data = try? Data(contentsOf: historyURL),
           let decoded = try? JSONDecoder().decode([HistoryRecord].self, from: data) {
            history = decoded
        } else {
            history = []
        }
    }

    // MARK: - Settings

    func getSettings() -> DSSettings {
        lock.lock(); defer { lock.unlock() }
        return settings
    }

    func updateSettings(_ mutate: (inout DSSettings) -> Void) {
        lock.lock()
        mutate(&settings)
        let copy = settings
        lock.unlock()
        if let data = try? JSONEncoder().encode(copy) {
            try? data.write(to: settingsURL, options: .atomic)
        }
    }

    func resetSettings() {
        updateSettings { $0 = DSSettings() }
    }

    // MARK: - History

    func listHistory() -> [HistoryRecord] {
        lock.lock(); defer { lock.unlock() }
        return history.sorted { $0.timestamp > $1.timestamp }
    }

    func addHistory(_ records: [HistoryRecord]) {
        guard !records.isEmpty else { return }
        lock.lock()
        history.append(contentsOf: records)
        if history.count > 2000 {
            history = Array(history.suffix(2000))
        }
        let copy = history
        lock.unlock()
        if let data = try? JSONEncoder().encode(copy) {
            try? data.write(to: historyURL, options: .atomic)
        }
    }

    func markRestored(id: String) {
        lock.lock()
        if let idx = history.firstIndex(where: { $0.id == id }) {
            history[idx].restored = true
        }
        let copy = history
        lock.unlock()
        if let data = try? JSONEncoder().encode(copy) {
            try? data.write(to: historyURL, options: .atomic)
        }
    }

    func clearHistory() {
        lock.lock()
        history.removeAll()
        lock.unlock()
        if let data = try? JSONEncoder().encode([HistoryRecord]()) {
            try? data.write(to: historyURL, options: .atomic)
        }
    }

    // MARK: - Scan Sessions

    func saveSession(_ result: ScanResult) {
        let fileURL = sessionsDir.appendingPathComponent("\(result.id).json")
        if let data = try? JSONEncoder().encode(result) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    func listSessions() -> [ScanSessionSummary] {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: sessionsDir, includingPropertiesForKeys: nil) else {
            return []
        }
        var out: [ScanSessionSummary] = []
        for u in urls where u.pathExtension == "json" {
            if let data = try? Data(contentsOf: u),
               let res = try? JSONDecoder().decode(ScanResult.self, from: data) {
                out.append(ScanSessionSummary(
                    id: res.id,
                    timestamp: res.timestamp,
                    roots: res.roots,
                    groupCount: res.groups.count,
                    duplicateCount: res.totalDuplicateFiles,
                    reclaimableBytes: res.totalReclaimableBytes
                ))
            }
        }
        return out.sorted { $0.timestamp > $1.timestamp }
    }

    func loadSession(id: String) -> ScanResult? {
        let fileURL = sessionsDir.appendingPathComponent("\(id).json")
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(ScanResult.self, from: data)
    }

    func deleteSession(id: String) {
        let fileURL = sessionsDir.appendingPathComponent("\(id).json")
        try? FileManager.default.removeItem(at: fileURL)
    }
}
