import Foundation

final class MVBStorage {
    private let lock = NSLock()
    private let stateURL: URL
    let runtimeDir: URL
    private var state: MVBPersistedState

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dataDir = appSupport.appendingPathComponent("MacVBox", isDirectory: true)
        self.runtimeDir = dataDir.appendingPathComponent("runtime", isDirectory: true)
        try? FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: runtimeDir, withIntermediateDirectories: true)
        self.stateURL = dataDir.appendingPathComponent("state.json")

        if let data = try? Data(contentsOf: stateURL),
           let decoded = try? JSONDecoder().decode(MVBPersistedState.self, from: data) {
            self.state = decoded
        } else {
            self.state = MVBPersistedState(
                settings: AppSettings.defaults(),
                vms: [],
                snapshots: [],
                media: [],
                logs: []
            )
            self.persistLocked()
        }
    }

    private func persistLocked() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(state) {
            try? data.write(to: stateURL, options: .atomic)
        }
    }

    // MARK: - Settings

    func getSettings() -> AppSettings {
        lock.lock()
        defer { lock.unlock() }
        return state.settings
    }

    func updateSettings(_ mutate: (inout AppSettings) -> Void) {
        lock.lock()
        mutate(&state.settings)
        persistLocked()
        lock.unlock()
    }

    // MARK: - VMs

    func listVMs(search: String = "") -> [VMConfig] {
        lock.lock()
        let all = state.vms
        lock.unlock()

        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = q.isEmpty ? all : all.filter { vm in
            vm.name.lowercased().contains(q)
                || vm.osFamily.lowercased().contains(q)
                || vm.osVersion.lowercased().contains(q)
                || vm.architecture.lowercased().contains(q)
        }
        return filtered.sorted { lhs, rhs in
            lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    func getVM(id: String) -> VMConfig? {
        lock.lock()
        defer { lock.unlock() }
        return state.vms.first { $0.id == id }
    }

    func saveVM(_ vm: VMConfig) {
        lock.lock()
        if let idx = state.vms.firstIndex(where: { $0.id == vm.id }) {
            state.vms[idx] = vm
        } else {
            state.vms.append(vm)
        }
        persistLocked()
        lock.unlock()
    }

    func updateVMState(id: String, state newState: String) {
        lock.lock()
        if let idx = state.vms.firstIndex(where: { $0.id == id }) {
            state.vms[idx].state = newState
            state.vms[idx].updatedAt = MVBConstants.utcNowString()
            persistLocked()
        }
        lock.unlock()
    }

    func deleteVM(id: String) {
        lock.lock()
        state.vms.removeAll { $0.id == id }
        state.snapshots.removeAll { $0.vmID == id }
        state.logs.removeAll { $0.vmID == id }
        persistLocked()
        lock.unlock()
    }

    // MARK: - Snapshots

    func listSnapshots(vmID: String) -> [SnapshotRecord] {
        lock.lock()
        defer { lock.unlock() }
        return state.snapshots.filter { $0.vmID == vmID }
    }

    func addSnapshot(_ snap: SnapshotRecord) {
        lock.lock()
        state.snapshots.insert(snap, at: 0)
        persistLocked()
        lock.unlock()
    }

    func deleteSnapshot(id: String) {
        lock.lock()
        state.snapshots.removeAll { $0.id == id }
        persistLocked()
        lock.unlock()
    }

    // MARK: - Virtual Media Registry

    func listMedia() -> [VirtualDiskRecord] {
        lock.lock()
        defer { lock.unlock() }
        return state.media
    }

    func registerMedia(_ rec: VirtualDiskRecord) {
        lock.lock()
        if let idx = state.media.firstIndex(where: { $0.path == rec.path }) {
            state.media[idx] = rec
        } else {
            state.media.insert(rec, at: 0)
        }
        persistLocked()
        lock.unlock()
    }

    func removeMedia(id: String) {
        lock.lock()
        state.media.removeAll { $0.id == id }
        persistLocked()
        lock.unlock()
    }

    // MARK: - Logs

    func addLog(vmID: String, level: String, message: String) {
        lock.lock()
        state.logs.append(VMLogEntry(timestamp: MVBConstants.utcNowString(), vmID: vmID, level: level, message: message))
        if state.logs.count > 1000 {
            state.logs.removeFirst(state.logs.count - 1000)
        }
        persistLocked()
        lock.unlock()
    }

    func listLogs(vmID: String) -> [VMLogEntry] {
        lock.lock()
        defer { lock.unlock() }
        return state.logs.filter { $0.vmID == vmID }
    }

    func clearLogs(vmID: String) {
        lock.lock()
        state.logs.removeAll { $0.vmID == vmID }
        persistLocked()
        lock.unlock()
    }
}
