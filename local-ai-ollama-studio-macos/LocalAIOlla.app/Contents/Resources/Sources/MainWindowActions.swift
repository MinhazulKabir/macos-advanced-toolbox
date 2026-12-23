import AppKit
import Foundation
import UniformTypeIdentifiers

// MARK: - Actions, Agent Loop, File Tree, Editor, Terminal, Models & Settings

extension OllaMainWindowController: NSOutlineViewDataSource, NSOutlineViewDelegate, NSTableViewDataSource, NSTableViewDelegate, NSTextViewDelegate {

    // MARK: - Initial Load & Refresh

    func loadInitialData() {
        setActiveWorkspace(activeWorkspace, recordRecent: true)
        reloadHistoryList()
        refreshOllamaStatusAndModels()
        updateModeUI()
        renderActiveTranscript()
    }

    func refreshAllState() {
        refreshFileTree()
        reloadHistoryList()
        refreshOllamaStatusAndModels()
    }

    func setActiveWorkspace(_ path: String, recordRecent: Bool) {
        let expanded = (path as NSString).expandingTildeInPath
        let clean = (expanded as NSString).standardizingPath
        var isDir: ObjCBool = false
        if !FileManager.default.fileExists(atPath: clean, isDirectory: &isDir) {
            try? FileManager.default.createDirectory(atPath: clean, withIntermediateDirectories: true)
            isDir = true
        }
        guard isDir.boolValue else {
            showAlertBanner("Selected path is not a directory: \(clean)")
            return
        }
        activeWorkspace = clean
        if recordRecent {
            storage.recordRecentProject(clean)
        }
        let folderName = (clean as NSString).lastPathComponent
        projectNameLabel.stringValue = folderName
        workspacePathField.stringValue = clean
        let detected = OllaAgentTools.detectStack(workspace: clean)
        stackBadge.text = detected
        composerProjectBadge.text = "📁 \(folderName) • Full Access"
        composerFooterProjectLabel.stringValue = "📁 \(clean)"
        composerFooterStatusLabel.stringValue = "Project attached: \(folderName)"
        reloadRecentProjectsMenu()
        refreshFileTree()
    }

    private func reloadRecentProjectsMenu() {
        recentProjectsPopup.removeAllItems()
        recentProjectsPopup.addItem(withTitle: "Recent Projects...")
        for path in storage.getRecentProjects() {
            let name = (path as NSString).lastPathComponent
            let item = NSMenuItem(title: "\(name) — \(path)", action: nil, keyEquivalent: "")
            item.representedObject = path
            recentProjectsPopup.menu?.addItem(item)
        }
    }

    func refreshFileTree() {
        let ws = activeWorkspace
        DispatchQueue.global(qos: .userInitiated).async {
            let nodes = OllaAgentTools.buildFileTree(workspace: ws, maxDepth: 5)
            DispatchQueue.main.async {
                self.fileTreeRoots = nodes
                self.fileOutlineView.reloadData()
                self.stackBadge.text = OllaAgentTools.detectStack(workspace: ws)
            }
        }
    }

    func reloadHistoryList() {
        let query = historySearchField.stringValue
        filteredChats = storage.listChats(search: query)
        historyTableView.reloadData()
    }

    // MARK: - Ollama Health & Models

    func refreshOllamaStatusAndModels() {
        let url = storage.getSettings().ollamaURL
        let client = OllamaClient(baseURL: url)
        ollamaStatusLabel.stringValue = "Checking Ollama..."
        ollamaDotView.layer?.backgroundColor = OllaTheme.warning.cgColor

        client.checkHealth { online, versionOrErr in
            DispatchQueue.main.async {
                self.ollamaOnline = online
                if online {
                    self.ollamaDotView.layer?.backgroundColor = OllaTheme.success.cgColor
                    self.ollamaStatusLabel.stringValue = "Ollama v\(versionOrErr)"
                    self.startOllamaButton.isHidden = true
                    self.hideAlertBanner()
                    self.fetchInstalledModels()
                } else {
                    self.ollamaDotView.layer?.backgroundColor = OllaTheme.danger.cgColor
                    self.ollamaStatusLabel.stringValue = "Ollama Offline"
                    self.startOllamaButton.isHidden = false
                    self.showAlertBanner("Ollama is not running at \(url). Click 'Start' in the sidebar or run `ollama serve`.")
                }
            }
        }
    }

    private func fetchInstalledModels() {
        let client = OllamaClient(baseURL: storage.getSettings().ollamaURL)
        client.listModels { result in
            DispatchQueue.main.async {
                switch result {
                case .success(let models):
                    self.localModels = models
                    self.populateModelDropdown()
                    self.modelsTableView.reloadData()
                case .failure(let err):
                    self.showAlertBanner("Failed to load Ollama models: \(err.localizedDescription)")
                }
            }
        }
    }

    private func populateModelDropdown() {
        let prev = modelPopup.titleOfSelectedItem ?? storage.getSettings().lastModel
        modelPopup.removeAllItems()
        if localModels.isEmpty {
            modelPopup.addItem(withTitle: "No local models (Pull in Models tab)")
            return
        }
        for m in localModels {
            modelPopup.addItem(withTitle: m.name)
        }
        if !prev.isEmpty, let idx = localModels.firstIndex(where: { $0.name == prev }) {
            modelPopup.selectItem(at: idx)
        } else {
            modelPopup.selectItem(at: 0)
            storage.updateSettings { $0.lastModel = self.localModels[0].name }
        }
    }

    var selectedModelName: String {
        guard !localModels.isEmpty else { return "" }
        return modelPopup.titleOfSelectedItem ?? localModels[0].name
    }

    // MARK: - Alert Banner

    func showAlertBanner(_ message: String) {
        alertBannerLabel.stringValue = message
        alertBannerView.isHidden = false
        alertBannerHeightConstraint.constant = 36
    }

    func hideAlertBanner() {
        alertBannerView.isHidden = true
        alertBannerHeightConstraint.constant = 0
    }

    // MARK: - Sidebar & Topbar Actions

    @objc func actionToggleTheme() { toggleTheme() }

    func toggleTheme() {
        OllaTheme.isDark.toggle()
        storage.updateSettings { $0.darkMode = OllaTheme.isDark }
        applyTheme()
    }

    @objc func actionPickProjectFolder() { pickProjectFolder() }

    func pickProjectFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Open Project Folder"
        panel.directoryURL = URL(fileURLWithPath: activeWorkspace)
        if panel.runModal() == .OK, let url = panel.url {
            setActiveWorkspace(url.path, recordRecent: true)
        }
    }

    func handleDroppedURLs(_ urls: [URL]) {
        var attachedFiles: [URL] = []
        for url in urls {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                setActiveWorkspace(url.path, recordRecent: true)
                switchMode(to: "agent")
                hideAlertBanner()
                return
            } else {
                attachedFiles.append(url)
            }
        }
        if !attachedFiles.isEmpty {
            attachFileURLs(attachedFiles)
        }
    }

    private func attachFileURLs(_ urls: [URL]) {
        for url in urls {
            let ext = url.pathExtension.lowercased()
            if OllaConstants.imageExtensions.contains(ext) {
                if let b64 = OllaImageIO.encodeImageToBase64JPEG(url: url) {
                    pendingAttachments.append(OllaAttachment(
                        id: UUID().uuidString,
                        name: url.lastPathComponent,
                        path: url.path,
                        isImage: true,
                        base64Image: b64,
                        textContent: nil
                    ))
                }
            } else if let text = try? String(contentsOf: url, encoding: .utf8) {
                let clipped = text.count > 24000 ? String(text.prefix(24000)) + "\n...(truncated)" : text
                pendingAttachments.append(OllaAttachment(
                    id: UUID().uuidString,
                    name: url.lastPathComponent,
                    path: url.path,
                    isImage: false,
                    base64Image: nil,
                    textContent: clipped
                ))
            }
        }
        rebuildAttachmentBar()
    }

    @objc func actionGoWorkspacePath() {
        let raw = workspacePathField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        setActiveWorkspace(raw, recordRecent: true)
    }

    @objc func actionSelectRecentProject() {
        guard let item = recentProjectsPopup.selectedItem,
              let path = item.representedObject as? String else { return }
        setActiveWorkspace(path, recordRecent: true)
        recentProjectsPopup.selectItem(at: 0)
    }

    @objc func actionRefreshOllama() {
        refreshOllamaStatusAndModels()
    }

    @objc func actionStartOllama() {
        startOllamaButton.isEnabled = false
        ollamaStatusLabel.stringValue = "Starting Ollama..."
        OllamaClient.startLocalOllama { ok, msg in
            DispatchQueue.main.async {
                self.startOllamaButton.isEnabled = true
                if !ok {
                    self.showAlertBanner(msg)
                }
                self.refreshOllamaStatusAndModels()
            }
        }
    }

    func updateSidebarTabVisibility() {
        let idx = sidebarTabsPill.selectedIndex
        filesPane.isHidden = idx != 0
        historyPane.isHidden = idx != 1
        modelsPane.isHidden = idx != 2
    }

    func switchMode(to mode: String) {
        currentMode = mode
        storage.updateSettings { $0.lastMode = mode }
        updateModeUI()
    }

    func updateModeUI() {
        let isAgent = (currentMode == "agent")
        modePill.selectedIndex = isAgent ? 0 : 1
        sendButton.title = isAgent ? "Run ↵" : "Send ↵"
        sendButton.updateAppearance()
        autoRunCheckbox.isEnabled = isAgent
        autoRunCheckbox.isHidden = !isAgent

        if isAgent {
            welcomeBadge.accentColor = OllaTheme.accent
            welcomeBadge.text = "⚡ Full-Access Agent • 100% Offline • Native macOS"
            welcomeTitleLabel.stringValue = "Build Full Software Locally"
            welcomeSubtitleLabel.stringValue = "Inspect files, write & edit code, and run commands directly inside your project folder."
            promptPlaceholderLabel.stringValue = "Ask LocalAIOlla Agent to inspect, build, edit, or debug your project..."
        } else {
            welcomeBadge.accentColor = OllaTheme.accentTeal
            welcomeBadge.text = "💬 Private Offline Chat • Zero Cloud • Local Ollama"
            welcomeTitleLabel.stringValue = "Chat Privately With Local AI"
            welcomeSubtitleLabel.stringValue = "Fast, private conversations with your local Ollama models — attach screenshots or files anytime."
            promptPlaceholderLabel.stringValue = "Ask anything — 100% private offline chat..."
        }
    }

    @objc func actionSelectModel() {
        let name = selectedModelName
        guard !name.isEmpty else { return }
        storage.updateSettings { $0.lastModel = name }
    }

    @objc func actionToggleAutoRun() {
        let enabled = autoRunCheckbox.state == .on
        storage.updateSettings { $0.autoRunTools = enabled }
    }

    @objc func actionExportMarkdown() { exportCurrentChatMarkdown() }

    func exportCurrentChatMarkdown() {
        guard let chatID = activeChatID,
              let md = storage.exportChatMarkdown(chatID: chatID) else {
            showAlertBanner("No active chat to export.")
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "LocalAIOlla-Session.md"
        if panel.runModal() == .OK, let url = panel.url {
            try? md.write(to: url, atomically: true, encoding: .utf8)
            composerFooterStatusLabel.stringValue = "Exported \(url.lastPathComponent)"
        }
    }

    @objc func actionToggleWorkbench() { toggleWorkbenchVisibility() }

    func toggleWorkbenchVisibility() {
        isWorkbenchVisible.toggle()
        workbenchView.isHidden = !isWorkbenchVisible
        workbenchWidthConstraint.constant = isWorkbenchVisible ? 460 : 0
    }

    @objc func actionDismissAlertBanner() {
        hideAlertBanner()
    }

    // MARK: - Starter Cards & Sessions

    func triggerStarterCard(_ tag: Int) {
        switch tag {
        case 1:
            switchMode(to: "agent")
            promptTextView.string = "Analyze this entire project folder: summarize its architecture, tech stack, key files, and any potential bugs or improvements."
            promptPlaceholderLabel.isHidden = true
            sendCurrentPrompt()
        case 2:
            switchMode(to: "agent")
            promptTextView.string = "Build a complete, clean feature or utility in this project workspace. Inspect existing files first, then create/edit code and verify it runs."
            promptPlaceholderLabel.isHidden = false
            promptPlaceholderLabel.isHidden = !promptTextView.string.isEmpty
            window?.makeFirstResponder(promptTextView)
        default:
            createNewSession(mode: "chat")
        }
    }

    @objc func actionNewAgentSession() { createNewSession(mode: "agent") }
    @objc func actionNewChatSession() { createNewSession(mode: "chat") }

    func createNewSession(mode: String) {
        switchMode(to: mode)
        activeChatID = nil
        pendingAttachments.removeAll()
        rebuildAttachmentBar()
        renderActiveTranscript()
        window?.makeFirstResponder(promptTextView)
    }

    @objc func actionFilterHistory() {
        reloadHistoryList()
    }

    @objc func actionSelectHistoryRow() {
        let row = historyTableView.selectedRow
        guard row >= 0 && row < filteredChats.count else { return }
        let chat = filteredChats[row]
        activeChatID = chat.id
        currentMode = chat.mode
        updateModeUI()
        if !chat.workspace.isEmpty && FileManager.default.fileExists(atPath: chat.workspace) {
            setActiveWorkspace(chat.workspace, recordRecent: false)
        }
        renderActiveTranscript()
    }

    @objc func actionContextPinChat() {
        let row = historyTableView.clickedRow
        guard row >= 0 && row < filteredChats.count else { return }
        let id = filteredChats[row].id
        storage.updateChat(id: id) { $0.pinned.toggle() }
        reloadHistoryList()
    }

    @objc func actionContextRenameChat() {
        let row = historyTableView.clickedRow
        guard row >= 0 && row < filteredChats.count else { return }
        let chat = filteredChats[row]
        guard let newTitle = promptForText(title: "Rename Session", message: "Enter a new title:", defaultValue: chat.title) else { return }
        storage.updateChat(id: chat.id) { $0.title = newTitle }
        reloadHistoryList()
    }

    @objc func actionContextExportChat() {
        let row = historyTableView.clickedRow
        guard row >= 0 && row < filteredChats.count else { return }
        activeChatID = filteredChats[row].id
        exportCurrentChatMarkdown()
    }

    @objc func actionContextDeleteChat() {
        let row = historyTableView.clickedRow
        guard row >= 0 && row < filteredChats.count else { return }
        let id = filteredChats[row].id
        storage.deleteChat(id: id)
        if activeChatID == id {
            activeChatID = nil
            renderActiveTranscript()
        }
        reloadHistoryList()
    }

    // MARK: - File Tree Actions

    @objc func actionRefreshFileTree() {
        refreshFileTree()
    }

    @objc func actionCreateNewFile() {
        guard let rel = promptForText(title: "New File", message: "Relative path inside project (e.g. src/app.swift):", defaultValue: "untitled.txt") else { return }
        let res = OllaAgentTools.execute(tool: "write_file", arguments: ["path": rel, "content": ""], workspace: activeWorkspace)
        if res.ok {
            refreshFileTree()
            if let url = try? OllaAgentTools.resolveSafePath(workspace: activeWorkspace, relativePath: rel) {
                openFileInEditor(relativePath: rel, fullPath: url.path)
            }
        } else {
            showAlertBanner(res.output)
        }
    }

    @objc func actionCreateNewFolder() {
        guard let rel = promptForText(title: "New Folder", message: "Relative folder path inside project:", defaultValue: "new_folder") else { return }
        let res = OllaAgentTools.execute(tool: "create_directory", arguments: ["path": rel], workspace: activeWorkspace)
        if res.ok {
            refreshFileTree()
        } else {
            showAlertBanner(res.output)
        }
    }

    @objc func actionClickFileTree() {
        let row = fileOutlineView.selectedRow
        guard row >= 0, let node = fileOutlineView.item(atRow: row) as? OllaFileNode else { return }
        if node.isDirectory {
            if fileOutlineView.isItemExpanded(node) {
                fileOutlineView.collapseItem(node)
            } else {
                fileOutlineView.expandItem(node)
            }
        } else {
            openFileInEditor(relativePath: node.relativePath, fullPath: node.fullPath)
        }
    }

    @objc func actionContextOpenFile() {
        let row = fileOutlineView.clickedRow
        guard row >= 0, let node = fileOutlineView.item(atRow: row) as? OllaFileNode, !node.isDirectory else { return }
        openFileInEditor(relativePath: node.relativePath, fullPath: node.fullPath)
    }

    @objc func actionContextRenameFile() {
        let row = fileOutlineView.clickedRow
        guard row >= 0, let node = fileOutlineView.item(atRow: row) as? OllaFileNode else { return }
        guard let dst = promptForText(title: "Rename / Move", message: "New relative path:", defaultValue: node.relativePath), dst != node.relativePath else { return }
        let res = OllaAgentTools.execute(tool: "move_or_rename", arguments: ["source": node.relativePath, "destination": dst], workspace: activeWorkspace)
        if res.ok {
            refreshFileTree()
        } else {
            showAlertBanner(res.output)
        }
    }

    @objc func actionContextRevealFile() {
        let row = fileOutlineView.clickedRow
        guard row >= 0, let node = fileOutlineView.item(atRow: row) as? OllaFileNode else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: node.fullPath)])
    }

    @objc func actionContextDeleteFile() {
        let row = fileOutlineView.clickedRow
        guard row >= 0, let node = fileOutlineView.item(atRow: row) as? OllaFileNode else { return }
        let alert = NSAlert()
        alert.messageText = "Delete '\(node.relativePath)'?"
        alert.informativeText = "This will permanently remove the item from your project folder."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let res = OllaAgentTools.execute(tool: "delete_path", arguments: ["path": node.relativePath], workspace: activeWorkspace)
        if res.ok {
            refreshFileTree()
        } else {
            showAlertBanner(res.output)
        }
    }

    // MARK: - Multi-Tab Code Editor & Terminal

    func updateWorkbenchTabVisibility() {
        let idx = workbenchPill.selectedIndex
        editorPaneView.isHidden = idx != 0
        terminalPaneView.isHidden = idx != 1
    }

    func openFileInEditor(relativePath: String, fullPath: String) {
        if !isWorkbenchVisible {
            toggleWorkbenchVisibility()
        }
        workbenchPill.selectedIndex = 0
        updateWorkbenchTabVisibility()

        if let existingIdx = editorTabs.firstIndex(where: { $0.fullPath == fullPath }) {
            selectEditorTab(index: existingIdx)
            return
        }
        guard let content = try? String(contentsOfFile: fullPath, encoding: .utf8) else {
            showAlertBanner("Cannot open binary or unreadable file: \(relativePath)")
            return
        }
        let tab = OllaEditorTab(relativePath: relativePath, fullPath: fullPath, content: content, savedContent: content)
        editorTabs.append(tab)
        selectEditorTab(index: editorTabs.count - 1)
    }


    func syncEditorWithDisk(relativePath: String, fullPath: String) {
        guard let fresh = try? String(contentsOfFile: fullPath, encoding: .utf8) else { return }
        if let idx = editorTabs.firstIndex(where: { $0.fullPath == fullPath }) {
            editorTabs[idx].content = fresh
            editorTabs[idx].savedContent = fresh
            if activeEditorIndex == idx {
                codeEditorTextView.string = fresh
                editorSaveButton.isEnabled = false
            }
            rebuildEditorTabsBar()
        } else {
            openFileInEditor(relativePath: relativePath, fullPath: fullPath)
        }
    }

    func selectEditorTab(index: Int) {
        guard index >= 0 && index < editorTabs.count else {
            activeEditorIndex = -1
            editorActiveFileLabel.stringValue = "Click any file in the sidebar to edit"
            codeEditorTextView.string = ""
            editorSaveButton.isEnabled = false
            rebuildEditorTabsBar()
            return
        }
        activeEditorIndex = index
        let tab = editorTabs[index]
        editorActiveFileLabel.stringValue = tab.relativePath
        codeEditorTextView.string = tab.content
        editorSaveButton.isEnabled = tab.isDirty
        rebuildEditorTabsBar()
    }

    func rebuildEditorTabsBar() {
        for view in editorTabsStack.arrangedSubviews {
            editorTabsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for (idx, tab) in editorTabs.enumerated() {
            let group = NSStackView()
            group.orientation = .horizontal
            group.spacing = 2

            let title = tab.isDirty ? "• \(tab.name)" : tab.name
            let variant: OllaButtonVariant = (idx == activeEditorIndex) ? .subtleAccent : .secondary
            let btn = OllaPillButton(title: title, variant: variant, target: self, action: #selector(actionSelectEditorTabButton(_:)))
            btn.tag = idx
            btn.font = NSFont.systemFont(ofSize: 11.5, weight: idx == activeEditorIndex ? .semibold : .medium)
            btn.cornerRadiusValue = 7

            let closeBtn = OllaPillButton(title: "×", variant: .ghost, target: self, action: #selector(actionCloseEditorTabButton(_:)))
            closeBtn.tag = idx
            closeBtn.font = NSFont.systemFont(ofSize: 11, weight: .bold)

            group.addArrangedSubview(btn)
            group.addArrangedSubview(closeBtn)
            editorTabsStack.addArrangedSubview(group)
        }
    }

    @objc private func actionSelectEditorTabButton(_ sender: NSButton) {
        selectEditorTab(index: sender.tag)
    }

    @objc private func actionCloseEditorTabButton(_ sender: NSButton) {
        let idx = sender.tag
        guard idx >= 0 && idx < editorTabs.count else { return }
        editorTabs.remove(at: idx)
        if editorTabs.isEmpty {
            selectEditorTab(index: -1)
        } else {
            selectEditorTab(index: min(idx, editorTabs.count - 1))
        }
    }

    @objc func actionSaveEditorTab() { saveActiveEditorTab() }

    func saveActiveEditorTab() {
        guard activeEditorIndex >= 0 && activeEditorIndex < editorTabs.count else { return }
        let content = codeEditorTextView.string
        let fullPath = editorTabs[activeEditorIndex].fullPath
        do {
            try content.write(toFile: fullPath, atomically: true, encoding: .utf8)
            editorTabs[activeEditorIndex].content = content
            editorTabs[activeEditorIndex].savedContent = content
            editorSaveButton.isEnabled = false
            rebuildEditorTabsBar()
            composerFooterStatusLabel.stringValue = "Saved \(editorTabs[activeEditorIndex].name)"
        } catch {
            showAlertBanner("Failed to save file: \(error.localizedDescription)")
        }
    }

    func textDidChange(_ notification: Notification) {
        guard let tv = notification.object as? NSTextView, tv === codeEditorTextView else { return }
        guard activeEditorIndex >= 0 && activeEditorIndex < editorTabs.count else { return }
        editorTabs[activeEditorIndex].content = tv.string
        editorSaveButton.isEnabled = editorTabs[activeEditorIndex].isDirty
        rebuildEditorTabsBar()
    }

    @objc func actionRunTerminalCommand() {
        let cmd = terminalCommandField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return }
        terminalCommandField.stringValue = ""
        appendTerminalLine("\n$ \(cmd)\n")
        let ws = activeWorkspace
        DispatchQueue.global(qos: .userInitiated).async {
            let res = OllaAgentTools.runShellCommand(workspace: ws, command: cmd, timeoutSeconds: 90)
            DispatchQueue.main.async {
                self.appendTerminalLine(res.output + "\n")
                if res.mutatedWorkspace {
                    self.refreshFileTree()
                }
            }
        }
    }

    @objc func actionClearTerminal() {
        terminalOutputView.string = ""
    }

    private func appendTerminalLine(_ text: String) {
        terminalOutputView.string += text
        terminalOutputView.scrollToEndOfDocument(nil)
    }

    // MARK: - Models Pull & Delete

    @objc func actionQuickPullChip(_ sender: NSButton) {
        pullModelField.stringValue = sender.title
        actionPullModel()
    }

    @objc func actionPullModel() {
        let name = pullModelField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        activePullToken?.cancel()
        let token = OllamaCancellationToken()
        activePullToken = token

        pullProgressBar.isHidden = false
        pullProgressBar.doubleValue = 0
        pullStatusLabel.stringValue = "Pulling \(name)..."
        pullModelButton.isEnabled = false

        let client = OllamaClient(baseURL: storage.getSettings().ollamaURL)
        client.pullModel(
            name: name,
            token: token,
            onProgress: { status, fraction in
                DispatchQueue.main.async {
                    self.pullStatusLabel.stringValue = status
                    if let f = fraction {
                        self.pullProgressBar.doubleValue = f
                    }
                }
            },
            completion: { result in
                DispatchQueue.main.async {
                    self.pullModelButton.isEnabled = true
                    self.pullProgressBar.isHidden = true
                    switch result {
                    case .success:
                        self.pullStatusLabel.stringValue = "Installed \(name)"
                        self.fetchInstalledModels()
                    case .failure(let err):
                        self.pullStatusLabel.stringValue = "Pull failed: \(err.localizedDescription)"
                    }
                }
            }
        )
    }

    @objc func actionDeleteModelRow(_ sender: NSButton) {
        let idx = sender.tag
        guard idx >= 0 && idx < localModels.count else { return }
        let name = localModels[idx].name
        let alert = NSAlert()
        alert.messageText = "Delete local model '\(name)'?"
        alert.informativeText = "This frees disk space by removing the model from Ollama."
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let client = OllamaClient(baseURL: storage.getSettings().ollamaURL)
        client.deleteModel(name: name) { result in
            DispatchQueue.main.async {
                switch result {
                case .success:
                    self.fetchInstalledModels()
                case .failure(let err):
                    self.showAlertBanner("Delete model failed: \(err.localizedDescription)")
                }
            }
        }
    }

    // MARK: - Attachments

    @objc func actionAttachFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Attach"
        guard panel.runModal() == .OK else { return }

        for url in panel.urls {
            let ext = url.pathExtension.lowercased()
            if OllaConstants.imageExtensions.contains(ext) {
                if let b64 = OllaImageIO.encodeImageToBase64JPEG(url: url) {
                    pendingAttachments.append(OllaAttachment(
                        id: UUID().uuidString,
                        name: url.lastPathComponent,
                        path: url.path,
                        isImage: true,
                        base64Image: b64,
                        textContent: nil
                    ))
                }
            } else if let text = try? String(contentsOf: url, encoding: .utf8) {
                let clipped = text.count > 24000 ? String(text.prefix(24000)) + "\n...(truncated)" : text
                pendingAttachments.append(OllaAttachment(
                    id: UUID().uuidString,
                    name: url.lastPathComponent,
                    path: url.path,
                    isImage: false,
                    base64Image: nil,
                    textContent: clipped
                ))
            }
        }
        rebuildAttachmentBar()
    }

    private func rebuildAttachmentBar() {
        for v in attachmentBarStack.arrangedSubviews {
            attachmentBarStack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }
        if pendingAttachments.isEmpty {
            attachmentBarHeightConstraint.constant = 0
            return
        }
        attachmentBarHeightConstraint.constant = 26
        for (idx, att) in pendingAttachments.enumerated() {
            let prefix = att.isImage ? "🖼️" : "📄"
            let chip = OllaPillButton(title: "\(prefix) \(att.name) ×", variant: .subtleAccent, target: self, action: #selector(actionRemoveAttachment(_:)))
            chip.tag = idx
            chip.font = NSFont.systemFont(ofSize: 11, weight: .medium)
            chip.cornerRadiusValue = 6
            attachmentBarStack.addArrangedSubview(chip)
        }
    }

    @objc private func actionRemoveAttachment(_ sender: NSButton) {
        let idx = sender.tag
        guard idx >= 0 && idx < pendingAttachments.count else { return }
        pendingAttachments.remove(at: idx)
        rebuildAttachmentBar()
    }

    // MARK: - Streaming Chat & Multi-Step Full-Access Agent Loop

    @objc func actionSendPrompt() { sendCurrentPrompt() }

    @objc func actionStopGeneration() {
        activeRunToken?.cancel()
        composerFooterStatusLabel.stringValue = "Stopping..."
    }

    func sendCurrentPrompt() {
        guard !isStreaming else { return }
        let rawPrompt = promptTextView.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawPrompt.isEmpty || !pendingAttachments.isEmpty else { return }

        let model = selectedModelName
        guard !model.isEmpty else {
            showAlertBanner("No local Ollama model installed. Pull a model in the Models tab first (e.g. qwen2.5-coder:7b).")
            sidebarTabsPill.selectedIndex = 2
            updateSidebarTabVisibility()
            return
        }

        let settings = storage.getSettings()
        let mode = currentMode
        let ws = activeWorkspace
        let autoRun = autoRunCheckbox.state == .on

        let chatID: String
        if let existing = activeChatID, storage.getChat(id: existing) != nil {
            chatID = existing
        } else {
            let cleanTitle = rawPrompt.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            let shortTitle = cleanTitle.count > 48 ? String(cleanTitle.prefix(48)) + "..." : (cleanTitle.isEmpty ? "New Project Task" : cleanTitle)
            let created = storage.createChat(title: shortTitle, mode: mode, model: model, workspace: ws)
            chatID = created.id
            activeChatID = chatID
        }

        let attachmentsSnapshot = pendingAttachments
        pendingAttachments.removeAll()
        rebuildAttachmentBar()
        promptTextView.string = ""
        promptPlaceholderLabel.isHidden = false

        let userMsg = OllaMessage(
            role: "user",
            content: rawPrompt,
            attachmentNames: attachmentsSnapshot.map { $0.name }
        )
        storage.appendMessage(chatID: chatID, message: userMsg)

        let assistantMsg = OllaMessage(role: "assistant", content: "")
        storage.appendMessage(chatID: chatID, message: assistantMsg)
        let assistantMsgID = assistantMsg.id

        reloadHistoryList()
        renderActiveTranscript()

        isStreaming = true
        sendButton.isHidden = true
        stopButton.isHidden = false
        composerFooterStatusLabel.stringValue = mode == "agent" ? "Agent thinking..." : "Streaming..."

        let token = OllamaCancellationToken()
        activeRunToken = token

        DispatchQueue.global(qos: .userInitiated).async {
            self.runGenerationWorker(
                chatID: chatID,
                assistantMsgID: assistantMsgID,
                model: model,
                mode: mode,
                workspace: ws,
                settings: settings,
                autoRun: autoRun,
                attachments: attachmentsSnapshot,
                token: token
            )
        }
    }

    private func runGenerationWorker(
        chatID: String,
        assistantMsgID: String,
        model: String,
        mode: String,
        workspace: String,
        settings: OllaSettings,
        autoRun: Bool,
        attachments: [OllaAttachment],
        token: OllamaCancellationToken
    ) {
        let client = OllamaClient(baseURL: settings.ollamaURL)

        var apiMessages: [[String: Any]] = []
        let systemPrompt: String
        if mode == "agent" {
            let liveContext = OllaAgentTools.buildLiveProjectContext(workspace: workspace)
            systemPrompt = """
            \(settings.agentSystemPrompt)

            \(liveContext)

            \(OllaAgentTools.fallbackInstructions)
            """
        } else {
            systemPrompt = settings.chatSystemPrompt
        }
        apiMessages.append(["role": "system", "content": systemPrompt])

        if let session = storage.getChat(id: chatID) {
            for msg in session.messages where msg.id != assistantMsgID {
                var content = msg.content
                if msg.id == session.messages.dropLast().last?.id {
                    let textAtts = attachments.filter { !$0.isImage }
                    if !textAtts.isEmpty {
                        let extra = textAtts.map { "\n\n--- Attached File: \($0.name) ---\n\($0.textContent ?? "")" }.joined()
                        content += extra
                    }
                    var dict: [String: Any] = ["role": msg.role, "content": content]
                    let images = attachments.compactMap { $0.base64Image }
                    if !images.isEmpty {
                        dict["images"] = images
                    }
                    apiMessages.append(dict)
                } else {
                    apiMessages.append(["role": msg.role, "content": content])
                }
            }
        }

        let maxSteps = mode == "agent" ? max(1, min(30, settings.maxAgentSteps)) : 1
        var useNativeTools = (mode == "agent")

        var cumulativeContent = ""
        var cumulativeThinking = ""
        var cumulativeActions: [OllaToolAction] = []
        var workspaceChanged = false
        var lastRenderTime = CFAbsoluteTimeGetCurrent()

        do {
            for step in 1...maxSteps {
                if token.isCancelled { throw OllamaClientError.cancelled }

                DispatchQueue.main.async {
                    self.composerFooterStatusLabel.stringValue = mode == "agent"
                        ? "Agent step \(step)/\(maxSteps)..."
                        : "Streaming..."
                }

                var stepContent = ""
                var stepThinking = ""

                let onDeltaHandler: (String, String) -> Void = { cDelta, tDelta in
                    stepContent += cDelta
                    stepThinking += tDelta
                    let now = CFAbsoluteTimeGetCurrent()
                    if now - lastRenderTime >= 0.08 {
                        lastRenderTime = now
                        let previewContent = cumulativeContent.isEmpty ? stepContent : cumulativeContent + "\n\n" + stepContent
                        let previewThinking = cumulativeThinking.isEmpty ? stepThinking : cumulativeThinking + "\n\n" + stepThinking
                        self.storage.updateMessage(chatID: chatID, messageID: assistantMsgID) { m in
                            m.content = previewContent
                            m.thinking = previewThinking
                            m.toolActions = cumulativeActions
                        }
                        DispatchQueue.main.async {
                            self.renderActiveTranscript()
                        }
                    }
                }

                let response: OllamaChatResponse
                do {
                    response = try client.streamChatSync(
                        model: model,
                        messages: apiMessages,
                        tools: useNativeTools ? OllaAgentTools.ollamaToolsSchema : nil,
                        temperature: settings.temperature,
                        numCtx: settings.numCtx,
                        token: token,
                        onDelta: onDeltaHandler
                    )
                } catch OllamaClientError.httpStatus(let code, let body) where useNativeTools && (code == 400 || body.lowercased().contains("tool")) {
                    // Model does not support native Ollama tool-calling API -> seamlessly fall back to prompt-based tool_call protocol!
                    useNativeTools = false
                    stepContent = ""
                    stepThinking = ""
                    response = try client.streamChatSync(
                        model: model,
                        messages: apiMessages,
                        tools: nil,
                        temperature: settings.temperature,
                        numCtx: settings.numCtx,
                        token: token,
                        onDelta: onDeltaHandler
                    )
                }

                if !response.thinking.isEmpty {
                    cumulativeThinking = cumulativeThinking.isEmpty ? response.thinking : cumulativeThinking + "\n\n" + response.thinking
                }

                var toolCalls = response.toolCalls
                if mode == "agent" && toolCalls.isEmpty {
                    toolCalls = OllaAgentTools.parseFallbackToolCalls(from: response.content)
                }

                if !response.content.isEmpty {
                    cumulativeContent = cumulativeContent.isEmpty ? response.content : cumulativeContent + "\n\n" + response.content
                }

                storage.updateMessage(chatID: chatID, messageID: assistantMsgID) { m in
                    m.content = cumulativeContent
                    m.thinking = cumulativeThinking
                    m.toolActions = cumulativeActions
                }
                DispatchQueue.main.async {
                    self.renderActiveTranscript()
                }

                if mode != "agent" || toolCalls.isEmpty {
                    break
                }

                apiMessages.append(["role": "assistant", "content": response.content])

                for call in toolCalls {
                    if token.isCancelled { throw OllamaClientError.cancelled }
                    let summary = OllaAgentTools.summarizeArguments(call.arguments)

                    DispatchQueue.main.async {
                        self.composerFooterStatusLabel.stringValue = "Running tool: \(call.name)..."
                    }

                    var approved = true
                    if !autoRun && OllaAgentTools.mutatingTools.contains(call.name) {
                        approved = requestToolApprovalSync(tool: call.name, summary: summary)
                    }

                    let execResult: OllaToolExecutionResult
                    if approved {
                        execResult = OllaAgentTools.execute(tool: call.name, arguments: call.arguments, workspace: workspace)
                    } else {
                        execResult = OllaToolExecutionResult(ok: false, output: "User declined execution of \(call.name).", mutatedWorkspace: false)
                    }

                    if execResult.mutatedWorkspace {
                        workspaceChanged = true
                    }

                    let action = OllaToolAction(
                        id: UUID().uuidString,
                        tool: call.name,
                        argumentsSummary: summary,
                        ok: execResult.ok,
                        output: execResult.output
                    )
                    cumulativeActions.append(action)

                    apiMessages.append([
                        "role": "tool",
                        "content": "Tool \(call.name) (\(execResult.ok ? "OK" : "ERROR")):\n\(execResult.output)"
                    ])

                    storage.updateMessage(chatID: chatID, messageID: assistantMsgID) { m in
                        m.toolActions = cumulativeActions
                    }
                    DispatchQueue.main.async {
                        self.renderActiveTranscript()
                        if execResult.mutatedWorkspace {
                            self.refreshFileTree()
                        }
                        if execResult.ok && (call.name == "write_file" || call.name == "edit_file") {
                            if let rel = (call.arguments["path"] as? String) ?? (call.arguments["file_path"] as? String),
                               let url = try? OllaAgentTools.resolveSafePath(workspace: workspace, relativePath: rel) {
                                self.syncEditorWithDisk(relativePath: rel, fullPath: url.path)
                            }
                        } else if call.name == "run_command" {
                            if let cmd = (call.arguments["command"] as? String) ?? (call.arguments["cmd"] as? String) {
                                self.appendTerminalLine("\n[Agent] $ \(cmd)\n\(execResult.output)\n")
                            }
                        }
                    }
                }
            }

            DispatchQueue.main.async {
                self.finishStreaming(status: "Ready", refreshFiles: workspaceChanged)
            }
        } catch {
            let errText: String
            if case OllamaClientError.cancelled = error {
                errText = cumulativeContent.isEmpty ? "_Generation stopped._" : cumulativeContent + "\n\n_Generation stopped._"
            } else {
                errText = cumulativeContent.isEmpty
                    ? "Error: \(error.localizedDescription)"
                    : cumulativeContent + "\n\nError: \(error.localizedDescription)"
            }
            storage.updateMessage(chatID: chatID, messageID: assistantMsgID) { m in
                m.content = errText
                m.thinking = cumulativeThinking
                m.toolActions = cumulativeActions
            }
            DispatchQueue.main.async {
                self.renderActiveTranscript()
                self.finishStreaming(status: "Ready", refreshFiles: workspaceChanged)
            }
        }
    }

    private func requestToolApprovalSync(tool: String, summary: String) -> Bool {
        let sem = DispatchSemaphore(value: 0)
        var allowed = false
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "Approve Agent Tool: \(tool)?"
            alert.informativeText = "Arguments: \(summary)\n\nAllow LocalAIOlla Agent to execute this action in your project?"
            alert.alertStyle = .informational
            alert.addButton(withTitle: "Allow")
            alert.addButton(withTitle: "Deny")
            allowed = (alert.runModal() == .alertFirstButtonReturn)
            sem.signal()
        }
        sem.wait()
        return allowed
    }

    private func finishStreaming(status: String, refreshFiles: Bool) {
        isStreaming = false
        activeRunToken = nil
        sendButton.isHidden = false
        stopButton.isHidden = true
        composerFooterStatusLabel.stringValue = status
        reloadHistoryList()
        if refreshFiles {
            refreshFileTree()
        }
    }

    // MARK: - Modern Bubble Transcript Renderer (Zero-Flicker In-Place Streaming)

    func renderActiveTranscript() {
        guard let chatID = activeChatID, let chat = storage.getChat(id: chatID), !chat.messages.isEmpty else {
            welcomeContainerView.isHidden = false
            transcriptScrollView.isHidden = true
            clearTranscriptBubbles()
            return
        }
        welcomeContainerView.isHidden = true
        transcriptScrollView.isHidden = false

        // Fast path: if exact same message IDs are already displayed, update them in place (no flicker!)
        let existingIDs = transcriptStack.arrangedSubviews.compactMap { ($0 as? OllaMessageBubbleView)?.messageID }
        let newIDs = chat.messages.map { $0.id }
        if existingIDs == newIDs {
            for msg in chat.messages {
                messageBubblesByID[msg.id]?.update(message: msg)
            }
            scrollTranscriptToBottom()
            return
        }

        clearTranscriptBubbles()
        for msg in chat.messages {
            let bubble = OllaMessageBubbleView(message: msg, mode: chat.mode)
            transcriptStack.addArrangedSubview(bubble)
            bubble.widthAnchor.constraint(equalTo: transcriptStack.widthAnchor).isActive = true
            messageBubblesByID[msg.id] = bubble
        }
        scrollTranscriptToBottom()
    }

    private func clearTranscriptBubbles() {
        for v in transcriptStack.arrangedSubviews {
            transcriptStack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }
        messageBubblesByID.removeAll()
    }

    private func scrollTranscriptToBottom() {
        transcriptDocView.layoutSubtreeIfNeeded()
        let maxY = max(0, transcriptDocView.bounds.height - transcriptScrollView.contentView.bounds.height)
        transcriptScrollView.contentView.scroll(to: NSPoint(x: 0, y: maxY))
        transcriptScrollView.reflectScrolledClipView(transcriptScrollView.contentView)
    }

    // MARK: - Settings Modal Sheet

    @objc func actionOpenSettings() { openSettingsSheet() }

    func openSettingsSheet() {
        guard let parentWindow = self.window else { return }
        let settings = storage.getSettings()

        let sheet = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 520),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        sheet.title = "LocalAIOlla Settings"

        let root = NSView(frame: sheet.contentView!.bounds)
        root.autoresizingMask = [.width, .height]
        sheet.contentView = root

        func makeLabel(_ text: String, frame: NSRect) -> NSTextField {
            let l = NSTextField(labelWithString: text)
            l.frame = frame
            l.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
            return l
        }

        let urlField = NSTextField(string: settings.ollamaURL)
        urlField.frame = NSRect(x: 24, y: 454, width: 512, height: 26)
        root.addSubview(makeLabel("Ollama Server URL", frame: NSRect(x: 24, y: 484, width: 300, height: 18)))
        root.addSubview(urlField)

        let tempField = NSTextField(string: String(format: "%.2f", settings.temperature))
        tempField.frame = NSRect(x: 24, y: 396, width: 156, height: 26)
        root.addSubview(makeLabel("Temperature (0.0 – 1.5)", frame: NSRect(x: 24, y: 426, width: 164, height: 18)))
        root.addSubview(tempField)

        let ctxField = NSTextField(string: "\(settings.numCtx)")
        ctxField.frame = NSRect(x: 202, y: 396, width: 156, height: 26)
        root.addSubview(makeLabel("Context (num_ctx)", frame: NSRect(x: 202, y: 426, width: 156, height: 18)))
        root.addSubview(ctxField)

        let stepsField = NSTextField(string: "\(settings.maxAgentSteps)")
        stepsField.frame = NSRect(x: 380, y: 396, width: 156, height: 26)
        root.addSubview(makeLabel("Max Agent Steps (1 – 30)", frame: NSRect(x: 380, y: 426, width: 164, height: 18)))
        root.addSubview(stepsField)

        root.addSubview(makeLabel("Agent System Prompt", frame: NSRect(x: 24, y: 364, width: 300, height: 18)))
        let agentScroll = NSScrollView(frame: NSRect(x: 24, y: 234, width: 512, height: 124))
        agentScroll.hasVerticalScroller = true
        agentScroll.borderType = .bezelBorder
        let agentTV = NSTextView(frame: agentScroll.bounds)
        agentTV.isRichText = false
        agentTV.font = NSFont.systemFont(ofSize: 12.5)
        agentTV.string = settings.agentSystemPrompt
        agentScroll.documentView = agentTV
        root.addSubview(agentScroll)

        root.addSubview(makeLabel("Chat System Prompt", frame: NSRect(x: 24, y: 202, width: 300, height: 18)))
        let chatScroll = NSScrollView(frame: NSRect(x: 24, y: 72, width: 512, height: 124))
        chatScroll.hasVerticalScroller = true
        chatScroll.borderType = .bezelBorder
        let chatTV = NSTextView(frame: chatScroll.bounds)
        chatTV.isRichText = false
        chatTV.font = NSFont.systemFont(ofSize: 12.5)
        chatTV.string = settings.chatSystemPrompt
        chatScroll.documentView = chatTV
        root.addSubview(chatScroll)

        let cancelBtn = OllaPillButton(title: "Cancel", variant: .secondary)
        cancelBtn.frame = NSRect(x: 334, y: 20, width: 88, height: 32)

        let saveBtn = OllaPillButton(title: "Save Settings", variant: .primary)
        saveBtn.keyEquivalent = "\r"
        saveBtn.frame = NSRect(x: 430, y: 20, width: 106, height: 32)

        let helper = SettingsSheetHandler(
            parentWindow: parentWindow,
            sheet: sheet,
            onSave: {
                let newURL = urlField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                let newTemp = min(1.5, max(0.0, Double(tempField.stringValue) ?? settings.temperature))
                let newCtx = min(65536, max(4096, Int(ctxField.stringValue) ?? settings.numCtx))
                let newSteps = min(30, max(1, Int(stepsField.stringValue) ?? settings.maxAgentSteps))
                self.storage.updateSettings { s in
                    s.ollamaURL = newURL.isEmpty ? OllaConstants.defaultOllamaURL : newURL
                    s.temperature = newTemp
                    s.numCtx = newCtx
                    s.maxAgentSteps = newSteps
                    s.agentSystemPrompt = agentTV.string
                    s.chatSystemPrompt = chatTV.string
                }
                self.refreshOllamaStatusAndModels()
            }
        )
        cancelBtn.target = helper
        cancelBtn.action = #selector(SettingsSheetHandler.handleCancel)
        saveBtn.target = helper
        saveBtn.action = #selector(SettingsSheetHandler.handleSave)

        objc_setAssociatedObject(sheet, "settingsHelper", helper, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)

        root.addSubview(cancelBtn)
        root.addSubview(saveBtn)

        parentWindow.beginSheet(sheet, completionHandler: nil)
    }

    private func promptForText(title: String, message: String, defaultValue: String) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        input.stringValue = defaultValue
        alert.accessoryView = input
        alert.window.initialFirstResponder = input
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let val = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return val.isEmpty ? nil : val
    }

    // MARK: - NSOutlineViewDataSource & Delegate (File Tree)

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        if let node = item as? OllaFileNode {
            return node.children.count
        }
        return fileTreeRoots.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        if let node = item as? OllaFileNode {
            return node.children[index]
        }
        return fileTreeRoots[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        guard let node = item as? OllaFileNode else { return false }
        return node.isDirectory
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? OllaFileNode else { return nil }
        let id = NSUserInterfaceItemIdentifier("FileCell")
        let cell = (outlineView.makeView(withIdentifier: id, owner: self) as? NSTableCellView) ?? {
            let c = NSTableCellView()
            c.identifier = id
            let tf = NSTextField(labelWithString: "")
            tf.translatesAutoresizingMaskIntoConstraints = false
            tf.font = NSFont.systemFont(ofSize: 12.5, weight: .regular)
            tf.lineBreakMode = .byTruncatingTail
            c.addSubview(tf)
            c.textField = tf
            NSLayoutConstraint.activate([
                tf.leadingAnchor.constraint(equalTo: c.leadingAnchor, constant: 6),
                tf.trailingAnchor.constraint(equalTo: c.trailingAnchor, constant: -6),
                tf.centerYAnchor.constraint(equalTo: c.centerYAnchor)
            ])
            return c
        }()
        let icon = node.isDirectory ? "📁 " : "📄 "
        cell.textField?.stringValue = icon + node.name
        cell.textField?.textColor = OllaTheme.textPrimary
        return cell
    }

    // MARK: - NSTableViewDataSource & Delegate (History & Models)

    func numberOfRows(in tableView: NSTableView) -> Int {
        if tableView === historyTableView {
            return filteredChats.count
        }
        if tableView === modelsTableView {
            return localModels.count
        }
        return 0
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        if tableView === historyTableView {
            guard row >= 0 && row < filteredChats.count else { return nil }
            let chat = filteredChats[row]
            let cell = NSTableCellView()
            let title = NSTextField(labelWithString: (chat.pinned ? "📌 " : "") + (chat.mode == "agent" ? "⚡ " : "💬 ") + chat.title)
            title.translatesAutoresizingMaskIntoConstraints = false
            title.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
            title.textColor = OllaTheme.textPrimary
            title.lineBreakMode = .byTruncatingTail

            let sub = NSTextField(labelWithString: "\((chat.workspace as NSString).lastPathComponent) • \(chat.messages.count) messages")
            sub.translatesAutoresizingMaskIntoConstraints = false
            sub.font = NSFont.systemFont(ofSize: 11)
            sub.textColor = OllaTheme.textSecondary
            sub.lineBreakMode = .byTruncatingTail

            cell.addSubview(title)
            cell.addSubview(sub)
            NSLayoutConstraint.activate([
                title.topAnchor.constraint(equalTo: cell.topAnchor, constant: 7),
                title.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
                title.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -8),
                sub.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 3),
                sub.leadingAnchor.constraint(equalTo: title.leadingAnchor),
                sub.trailingAnchor.constraint(equalTo: title.trailingAnchor)
            ])
            return cell
        }

        if tableView === modelsTableView {
            guard row >= 0 && row < localModels.count else { return nil }
            let m = localModels[row]
            let cell = NSTableCellView()
            let nameLabel = NSTextField(labelWithString: m.name)
            nameLabel.translatesAutoresizingMaskIntoConstraints = false
            nameLabel.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold)
            nameLabel.textColor = OllaTheme.textPrimary
            nameLabel.lineBreakMode = .byTruncatingTail

            let sizeLabel = NSTextField(labelWithString: m.formattedSize)
            sizeLabel.translatesAutoresizingMaskIntoConstraints = false
            sizeLabel.font = NSFont.systemFont(ofSize: 11)
            sizeLabel.textColor = OllaTheme.textSecondary

            let delBtn = OllaPillButton(title: "Delete", variant: .danger, target: self, action: #selector(actionDeleteModelRow(_:)))
            delBtn.translatesAutoresizingMaskIntoConstraints = false
            delBtn.tag = row
            delBtn.font = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
            delBtn.cornerRadiusValue = 6

            cell.addSubview(nameLabel)
            cell.addSubview(sizeLabel)
            cell.addSubview(delBtn)
            NSLayoutConstraint.activate([
                nameLabel.topAnchor.constraint(equalTo: cell.topAnchor, constant: 6),
                nameLabel.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
                nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: delBtn.leadingAnchor, constant: -8),

                sizeLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),
                sizeLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),

                delBtn.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -8),
                delBtn.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                delBtn.heightAnchor.constraint(equalToConstant: 24)
            ])
            return cell
        }

        return nil
    }
}

// MARK: - Settings Sheet Button Target Helper

private final class SettingsSheetHandler: NSObject {
    weak var parentWindow: NSWindow?
    weak var sheet: NSWindow?
    let onSave: () -> Void

    init(parentWindow: NSWindow, sheet: NSWindow, onSave: @escaping () -> Void) {
        self.parentWindow = parentWindow
        self.sheet = sheet
        self.onSave = onSave
    }

    @objc func handleCancel() {
        if let parent = parentWindow, let s = sheet {
            parent.endSheet(s)
        }
    }

    @objc func handleSave() {
        onSave()
        if let parent = parentWindow, let s = sheet {
            parent.endSheet(s)
        }
    }
}
