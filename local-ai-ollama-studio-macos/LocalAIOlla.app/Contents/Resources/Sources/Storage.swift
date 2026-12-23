import Foundation

final class OllaStorage {
    private let lock = NSLock()
    private let stateURL: URL
    private let defaultWorkspacePath: String
    private var state: OllaPersistedState

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dataDir = appSupport.appendingPathComponent("LocalAIOlla", isDirectory: true)
        try? FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
        self.stateURL = dataDir.appendingPathComponent("state.json")

        let demoDir = Self.resolveDefaultWorkspace(dataDir: dataDir)
        self.defaultWorkspacePath = demoDir.path

        if let data = try? Data(contentsOf: stateURL),
           let decoded = try? Self.decoder().decode(OllaPersistedState.self, from: data) {
            self.state = decoded
            if self.state.settings.lastWorkspace.isEmpty || !FileManager.default.fileExists(atPath: self.state.settings.lastWorkspace) {
                self.state.settings.lastWorkspace = demoDir.path
            }
        } else {
            self.state = OllaPersistedState(
                settings: OllaSettings.defaults(defaultWorkspace: demoDir.path),
                recentProjects: [demoDir.path],
                chats: []
            )
            self.persistLocked()
        }
    }

    private static func resolveDefaultWorkspace(dataDir: URL) -> URL {
        let userDemo = dataDir.appendingPathComponent("workspace_demo", isDirectory: true)
        if !FileManager.default.fileExists(atPath: userDemo.path) {
            try? FileManager.default.createDirectory(at: userDemo, withIntermediateDirectories: true)
            if let bundled = Bundle.main.resourceURL?.appendingPathComponent("workspace_demo/welcome.txt"),
               FileManager.default.fileExists(atPath: bundled.path) {
                let dst = userDemo.appendingPathComponent("welcome.txt")
                try? FileManager.default.copyItem(at: bundled, to: dst)
            } else {
                let dst = userDemo.appendingPathComponent("welcome.txt")
                let text = "Welcome to LocalAIOlla v\(OllaConstants.appVersion)!\nOpen any project folder from the sidebar to start building offline with Ollama.\n"
                try? text.write(to: dst, atomically: true, encoding: .utf8)
            }
        }
        return userDemo
    }

    private static func encoder() -> JSONEncoder {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return enc
    }

    private static func decoder() -> JSONDecoder {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }

    private func persistLocked() {
        if let data = try? Self.encoder().encode(state) {
            try? data.write(to: stateURL, options: .atomic)
        }
    }

    var defaultWorkspace: String {
        defaultWorkspacePath
    }

    func getSettings() -> OllaSettings {
        lock.lock()
        defer { lock.unlock() }
        return state.settings
    }

    func updateSettings(_ mutate: (inout OllaSettings) -> Void) {
        lock.lock()
        mutate(&state.settings)
        persistLocked()
        lock.unlock()
    }

    func getRecentProjects() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return state.recentProjects
    }

    func recordRecentProject(_ path: String) {
        let clean = (path as NSString).standardizingPath
        guard !clean.isEmpty else { return }
        lock.lock()
        state.recentProjects.removeAll { $0 == clean }
        state.recentProjects.insert(clean, at: 0)
        if state.recentProjects.count > 12 {
            state.recentProjects = Array(state.recentProjects.prefix(12))
        }
        state.settings.lastWorkspace = clean
        persistLocked()
        lock.unlock()
    }

    func listChats(search: String = "") -> [OllaChatSession] {
        lock.lock()
        let all = state.chats
        lock.unlock()

        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered: [OllaChatSession]
        if q.isEmpty {
            filtered = all
        } else {
            filtered = all.filter { chat in
                if chat.title.lowercased().contains(q) { return true }
                if chat.workspace.lowercased().contains(q) { return true }
                return chat.messages.contains { $0.content.lowercased().contains(q) }
            }
        }
        return filtered.sorted { lhs, rhs in
            if lhs.pinned != rhs.pinned {
                return lhs.pinned && !rhs.pinned
            }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    func getChat(id: String) -> OllaChatSession? {
        lock.lock()
        defer { lock.unlock() }
        return state.chats.first { $0.id == id }
    }

    @discardableResult
    func createChat(title: String, mode: String, model: String, workspace: String) -> OllaChatSession {
        let chat = OllaChatSession(
            title: title.isEmpty ? (mode == "agent" ? "New Agent Task" : "New Chat") : title,
            mode: mode,
            model: model,
            workspace: workspace
        )
        lock.lock()
        state.chats.insert(chat, at: 0)
        persistLocked()
        lock.unlock()
        return chat
    }

    func updateChat(id: String, _ mutate: (inout OllaChatSession) -> Void) {
        lock.lock()
        if let idx = state.chats.firstIndex(where: { $0.id == id }) {
            mutate(&state.chats[idx])
            state.chats[idx].updatedAt = Date()
            persistLocked()
        }
        lock.unlock()
    }

    func deleteChat(id: String) {
        lock.lock()
        state.chats.removeAll { $0.id == id }
        persistLocked()
        lock.unlock()
    }

    func appendMessage(chatID: String, message: OllaMessage) {
        lock.lock()
        if let idx = state.chats.firstIndex(where: { $0.id == chatID }) {
            state.chats[idx].messages.append(message)
            state.chats[idx].updatedAt = Date()
            persistLocked()
        }
        lock.unlock()
    }

    func updateMessage(chatID: String, messageID: String, _ mutate: (inout OllaMessage) -> Void) {
        lock.lock()
        if let cIdx = state.chats.firstIndex(where: { $0.id == chatID }),
           let mIdx = state.chats[cIdx].messages.firstIndex(where: { $0.id == messageID }) {
            mutate(&state.chats[cIdx].messages[mIdx])
            state.chats[cIdx].updatedAt = Date()
            persistLocked()
        }
        lock.unlock()
    }

    func exportChatMarkdown(chatID: String) -> String? {
        guard let chat = getChat(id: chatID) else { return nil }
        let df = ISO8601DateFormatter()
        var lines: [String] = []
        lines.append("# \(chat.title)")
        lines.append("")
        lines.append("- **Mode:** \(chat.mode == "agent" ? "Full-Access Agent" : "Offline Chat")")
        lines.append("- **Model:** `\(chat.model)`")
        lines.append("- **Project:** `\(chat.workspace)`")
        lines.append("- **Updated:** \(df.string(from: chat.updatedAt))")
        lines.append("")
        lines.append("---")
        lines.append("")
        for msg in chat.messages {
            let roleTitle = msg.role == "user" ? "## User" : "## Assistant"
            lines.append(roleTitle)
            lines.append("")
            if !msg.attachmentNames.isEmpty {
                lines.append("_Attachments: \(msg.attachmentNames.joined(separator: ", "))_")
                lines.append("")
            }
            if !msg.thinking.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append("<details><summary>Thinking</summary>")
                lines.append("")
                lines.append(msg.thinking)
                lines.append("")
                lines.append("</details>")
                lines.append("")
            }
            if !msg.toolActions.isEmpty {
                lines.append("### Tool Actions")
                for action in msg.toolActions {
                    let badge = action.ok ? "OK" : "ERROR"
                    lines.append("- **\(action.tool)** (`\(badge)`): \(action.argumentsSummary)")
                }
                lines.append("")
            }
            lines.append(msg.content)
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
}
