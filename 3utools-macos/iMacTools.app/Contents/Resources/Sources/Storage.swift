import Foundation

struct IMTPersistedState: Codable {
    var darkMode: Bool = true
    var deviceHistory: [ConnectedDevice] = []
    var verificationReports: [VerificationReport] = []
    var backupRecords: [BackupRecord] = []
}

final class IMTStorage {
    static let shared = IMTStorage()
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "com.imactools.storage", qos: .utility)
    private let stateURL: URL
    private var _state: IMTPersistedState

    var state: IMTPersistedState {
        lock.lock()
        defer { lock.unlock() }
        return _state
    }

    private init() {
        IMTConstants.ensureDirectories()
        stateURL = IMTConstants.appSupportDir.appendingPathComponent("state.json")
        if let data = try? Data(contentsOf: stateURL),
           let decoded = try? JSONDecoder().decode(IMTPersistedState.self, from: data) {
            _state = decoded
        } else {
            _state = IMTPersistedState()
        }
    }

    private func persistLocked() {
        let snapshot = _state
        let url = stateURL
        queue.async {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let data = try? encoder.encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    func setDarkMode(_ isDark: Bool) {
        lock.lock()
        _state.darkMode = isDark
        persistLocked()
        lock.unlock()
    }

    func recordDevice(_ device: ConnectedDevice) {
        var copy = device
        copy.isOnline = false
        copy.lastSeen = IMTConstants.isoTimestamp()
        lock.lock()
        _state.deviceHistory.removeAll { $0.udid == device.udid }
        _state.deviceHistory.insert(copy, at: 0)
        if _state.deviceHistory.count > 25 {
            _state.deviceHistory = Array(_state.deviceHistory.prefix(25))
        }
        persistLocked()
        lock.unlock()
    }

    func saveVerificationReport(_ report: VerificationReport) {
        lock.lock()
        _state.verificationReports.insert(report, at: 0)
        if _state.verificationReports.count > 40 {
            _state.verificationReports = Array(_state.verificationReports.prefix(40))
        }
        persistLocked()
        lock.unlock()
    }

    func addBackupRecord(_ record: BackupRecord) {
        lock.lock()
        _state.backupRecords.removeAll { $0.id == record.id }
        _state.backupRecords.insert(record, at: 0)
        persistLocked()
        lock.unlock()
    }

    func removeBackupRecord(id: String) {
        lock.lock()
        _state.backupRecords.removeAll { $0.id == id }
        persistLocked()
        lock.unlock()
    }
}
