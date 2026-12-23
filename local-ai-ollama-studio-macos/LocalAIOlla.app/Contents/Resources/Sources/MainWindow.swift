import AppKit
import Foundation
import UniformTypeIdentifiers

// MARK: - Custom Composer TextView (Enter sends, Shift+Enter newline + Placeholder)

final class OllaPromptTextView: NSTextView {
    var onSubmit: (() -> Void)?
    var onTextChanged: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 || event.keyCode == 76 {
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if !mods.contains(.shift) && !mods.contains(.option) {
                onSubmit?()
                return
            }
        }
        super.keyDown(with: event)
        onTextChanged?()
    }

    override func didChangeText() {
        super.didChangeText()
        onTextChanged?()
    }
}

// MARK: - Main Window Controller (Modern macOS Native IDE)

final class OllaMainWindowController: NSWindowController {
    let storage: OllaStorage

    // Active runtime state
    var activeWorkspace: String
    var currentMode: String
    var activeChatID: String?
    var localModels: [OllaLocalModel] = []
    var fileTreeRoots: [OllaFileNode] = []
    var filteredChats: [OllaChatSession] = []
    var editorTabs: [OllaEditorTab] = []
    var activeEditorIndex: Int = -1
    var pendingAttachments: [OllaAttachment] = []
    var activeRunToken: OllamaCancellationToken?
    var activePullToken: OllamaCancellationToken?
    var isStreaming: Bool = false
    var isWorkbenchVisible: Bool = true
    var ollamaOnline: Bool = false

    // Theme-aware collections
    var themedSurfaces: [OllaSurfaceView] = []
    var pillButtons: [OllaPillButton] = []
    var segmentedPills: [OllaSegmentedPill] = []
    var badgeLabels: [OllaBadgeLabel] = []
    var starterCards: [OllaStarterCardView] = []

    // Sidebar controls
    let sidebarView = OllaSurfaceView()
    let logoImageView = NSImageView()
    let brandTitleLabel = NSTextField(labelWithString: OllaConstants.appName)
    let brandSubtitleLabel = NSTextField(labelWithString: "Offline AI Studio")
    lazy var themeToggleButton = OllaPillButton(title: "◐", variant: .ghost, target: self, action: #selector(actionToggleTheme))

    let activeProjectHeaderLabel = NSTextField(labelWithString: "ACTIVE PROJECT")
    let projectNameLabel = NSTextField(labelWithString: "")
    let stackBadge = OllaBadgeLabel(text: "General", color: OllaTheme.accent)
    lazy var openFolderButton = OllaPillButton(title: "Open Folder", variant: .subtleAccent, target: self, action: #selector(actionPickProjectFolder))
    let workspacePathField = NSTextField()
    lazy var workspaceGoButton = OllaPillButton(title: "Go", variant: .secondary, target: self, action: #selector(actionGoWorkspacePath))
    let recentProjectsPopup = NSPopUpButton()

    let ollamaDotView = NSView()
    let ollamaStatusLabel = NSTextField(labelWithString: "Checking Ollama...")
    lazy var refreshOllamaButton = OllaPillButton(title: "↻", variant: .ghost, target: self, action: #selector(actionRefreshOllama))
    lazy var startOllamaButton = OllaPillButton(title: "Start", variant: .primary, target: self, action: #selector(actionStartOllama))

    let sidebarTabsPill = OllaSegmentedPill(items: ["Files", "History", "Models"], selectedIndex: 0)
    let filesPane = NSView()
    let historyPane = NSView()
    let modelsPane = NSView()

    // Files pane
    lazy var newFileButton = OllaPillButton(title: "+ File", variant: .secondary, target: self, action: #selector(actionCreateNewFile))
    lazy var newFolderButton = OllaPillButton(title: "+ Folder", variant: .secondary, target: self, action: #selector(actionCreateNewFolder))
    lazy var refreshFilesButton = OllaPillButton(title: "↻", variant: .ghost, target: self, action: #selector(actionRefreshFileTree))
    let fileOutlineView = NSOutlineView()

    // History pane
    lazy var newAgentButton = OllaPillButton(title: "⚡ New Agent", variant: .primary, target: self, action: #selector(actionNewAgentSession))
    lazy var newChatButton = OllaPillButton(title: "+ Chat", variant: .secondary, target: self, action: #selector(actionNewChatSession))
    let historySearchField = NSSearchField()
    let historyTableView = NSTableView()

    // Models pane
    let pullModelField = NSTextField()
    lazy var pullModelButton = OllaPillButton(title: "Pull", variant: .primary, target: self, action: #selector(actionPullModel))
    let pullProgressBar = NSProgressIndicator()
    let pullStatusLabel = NSTextField(labelWithString: "")
    let modelsTableView = NSTableView()

    // Sidebar footer
    lazy var settingsButton = OllaPillButton(title: "⚙ Settings", variant: .ghost, target: self, action: #selector(actionOpenSettings))
    let versionBadge = OllaBadgeLabel(text: "v\(OllaConstants.appVersion)", color: OllaTheme.accentPurple)

    // Main stage topbar
    let topbarView = OllaSurfaceView()
    let modePill = OllaSegmentedPill(items: ["⚡ Full-Access Agent", "💬 Chat"], selectedIndex: 0, equalWidth: false, accentActive: true)
    let modelPopup = NSPopUpButton()
    let autoRunCheckbox = NSButton(checkboxWithTitle: "Auto-Run Tools", target: nil, action: nil)
    lazy var exportMarkdownButton = OllaPillButton(title: "Export .md", variant: .ghost, target: self, action: #selector(actionExportMarkdown))
    lazy var toggleWorkbenchButton = OllaPillButton(title: "IDE Workbench", variant: .secondary, target: self, action: #selector(actionToggleWorkbench))

    // Alert banner
    let alertBannerView = OllaSurfaceView()
    let alertBannerLabel = NSTextField(labelWithString: "")
    lazy var alertBannerDismissButton = OllaPillButton(title: "✕", variant: .ghost, target: self, action: #selector(actionDismissAlertBanner))
    var alertBannerHeightConstraint: NSLayoutConstraint!

    // Center column (Welcome + Transcript + Composer)
    let centerColumnView = OllaSurfaceView()
    let welcomeContainerView = NSView()
    let welcomeTitleLabel = NSTextField(labelWithString: "Build Full Software Locally")
    let welcomeSubtitleLabel = NSTextField(labelWithString: "Your private macOS AI studio powered by local Ollama models — fast, offline, zero dependencies.")
    let welcomeBadge = OllaBadgeLabel(text: "100% Offline • Full Project Access • Native macOS", color: OllaTheme.accent)

    let transcriptScrollView = NSScrollView()
    let transcriptDocView = OllaFlippedView()
    let transcriptStack = NSStackView()
    var messageBubblesByID: [String: OllaMessageBubbleView] = [:]
    let rootDropSurface = OllaDropSurfaceView()
    let composerProjectBar = OllaSurfaceView()
    let composerProjectBadge = OllaBadgeLabel(text: "📁 Project • Full Access", color: OllaTheme.success)
    let composerDragHintLabel = NSTextField(labelWithString: "Drag & drop any project folder here")
    lazy var composerAddFolderButton = OllaPillButton(title: "📁 Add Project Folder", variant: .subtleAccent, target: self, action: #selector(actionPickProjectFolder))
    let attachmentBarStack = NSStackView()
    var attachmentBarHeightConstraint: NSLayoutConstraint!
    lazy var attachButton = OllaPillButton(title: "📎", variant: .ghost, target: self, action: #selector(actionAttachFile))
    let promptScrollView = NSScrollView()
    let promptTextView = OllaPromptTextView()
    let promptPlaceholderLabel = NSTextField(labelWithString: "Ask LocalAIOlla to inspect, build, edit, or debug your project...")
    lazy var sendButton = OllaPillButton(title: "Run ↵", variant: .primary, target: self, action: #selector(actionSendPrompt))
    lazy var stopButton = OllaPillButton(title: "Stop", variant: .danger, target: self, action: #selector(actionStopGeneration))
    let composerFooterProjectLabel = NSTextField(labelWithString: "")
    let composerFooterStatusLabel = NSTextField(labelWithString: "Ready")

    // Right IDE Workbench
    let workbenchView = OllaSurfaceView()
    var workbenchWidthConstraint: NSLayoutConstraint!
    let workbenchPill = OllaSegmentedPill(items: ["Code Editor", "Terminal"], selectedIndex: 0, equalWidth: false, accentActive: false)
    lazy var closeWorkbenchButton = OllaPillButton(title: "✕", variant: .ghost, target: self, action: #selector(actionToggleWorkbench))
    let editorPaneView = NSView()
    let terminalPaneView = NSView()

    // Code Editor controls
    let editorTabsScrollView = NSScrollView()
    let editorTabsStack = NSStackView()
    let editorActiveFileLabel = NSTextField(labelWithString: "Click any file in the sidebar to edit")
    lazy var editorSaveButton = OllaPillButton(title: "Save ⌘S", variant: .primary, target: self, action: #selector(actionSaveEditorTab))
    let codeEditorScrollView = NSScrollView()
    let codeEditorTextView = NSTextView()

    // Terminal controls
    let terminalScrollView = NSScrollView()
    let terminalOutputView = NSTextView()
    let terminalCommandField = NSTextField()
    lazy var terminalRunButton = OllaPillButton(title: "Run", variant: .primary, target: self, action: #selector(actionRunTerminalCommand))
    lazy var terminalClearButton = OllaPillButton(title: "Clear", variant: .ghost, target: self, action: #selector(actionClearTerminal))

    init(storage: OllaStorage) {
        self.storage = storage
        let settings = storage.getSettings()
        self.activeWorkspace = settings.lastWorkspace
        self.currentMode = settings.lastMode == "chat" ? "chat" : "agent"

        // Generous modern window size, safely clamped to user's visible display
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1520, height: 940)
        let targetWidth = min(1540, max(1180, visible.width - 60))
        let targetHeight = min(960, max(740, visible.height - 50))

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: targetWidth, height: targetHeight),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = OllaConstants.appName
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = false
        window.minSize = NSSize(width: 1120, height: 700)
        window.center()
        window.isReleasedWhenClosed = false

        super.init(window: window)
        buildUI()
        applyTheme()
        loadInitialData()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Build Complete Modern Layout

    private func buildUI() {
        guard let contentView = window?.contentView else { return }
        contentView.wantsLayer = true

        let rootSurface = rootDropSurface
        rootSurface.translatesAutoresizingMaskIntoConstraints = false
        rootSurface.fillColorProvider = { OllaTheme.windowBg }
        rootSurface.onDropURLs = { [weak self] urls in
            self?.handleDroppedURLs(urls)
        }
        contentView.addSubview(rootSurface)

        NSLayoutConstraint.activate([
            rootSurface.topAnchor.constraint(equalTo: contentView.topAnchor),
            rootSurface.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            rootSurface.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            rootSurface.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])

        buildSidebar(in: rootSurface)
        buildMainStage(in: rootSurface)
    }

    private func registerPill(_ btn: OllaPillButton) {
        btn.translatesAutoresizingMaskIntoConstraints = false
        pillButtons.append(btn)
    }

    // MARK: - Left Sidebar (316pt wide, seamless under traffic lights)

    private func buildSidebar(in parent: NSView) {
        sidebarView.translatesAutoresizingMaskIntoConstraints = false
        sidebarView.fillColorProvider = { OllaTheme.sidebarBg }
        sidebarView.borderColorProvider = { OllaTheme.border }
        sidebarView.borderWidthValue = 1
        themedSurfaces.append(sidebarView)
        parent.addSubview(sidebarView)

        NSLayoutConstraint.activate([
            sidebarView.topAnchor.constraint(equalTo: parent.topAnchor),
            sidebarView.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            sidebarView.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
            sidebarView.widthAnchor.constraint(equalToConstant: 316)
        ])

        // 1. Brand Header (below macOS traffic lights)
        let headerRow = NSView()
        headerRow.translatesAutoresizingMaskIntoConstraints = false
        sidebarView.addSubview(headerRow)

        logoImageView.translatesAutoresizingMaskIntoConstraints = false
        logoImageView.image = OllaImageIO.loadBundledLogo(maxPixelSize: 96)
        logoImageView.imageScaling = .scaleProportionallyUpOrDown
        logoImageView.wantsLayer = true
        logoImageView.layer?.cornerRadius = 10
        logoImageView.layer?.masksToBounds = true

        brandTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        brandTitleLabel.font = NSFont.systemFont(ofSize: 16, weight: .bold)

        brandSubtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        brandSubtitleLabel.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)

        registerPill(themeToggleButton)
        themeToggleButton.cornerRadiusValue = 15
        themeToggleButton.toolTip = "Toggle Dark / Light Mode (⌘⇧D)"

        headerRow.addSubview(logoImageView)
        headerRow.addSubview(brandTitleLabel)
        headerRow.addSubview(brandSubtitleLabel)
        headerRow.addSubview(themeToggleButton)

        NSLayoutConstraint.activate([
            headerRow.topAnchor.constraint(equalTo: sidebarView.topAnchor, constant: 34),
            headerRow.leadingAnchor.constraint(equalTo: sidebarView.leadingAnchor, constant: 16),
            headerRow.trailingAnchor.constraint(equalTo: sidebarView.trailingAnchor, constant: -16),
            headerRow.heightAnchor.constraint(equalToConstant: 42),

            logoImageView.leadingAnchor.constraint(equalTo: headerRow.leadingAnchor),
            logoImageView.centerYAnchor.constraint(equalTo: headerRow.centerYAnchor),
            logoImageView.widthAnchor.constraint(equalToConstant: 38),
            logoImageView.heightAnchor.constraint(equalToConstant: 38),

            brandTitleLabel.leadingAnchor.constraint(equalTo: logoImageView.trailingAnchor, constant: 11),
            brandTitleLabel.topAnchor.constraint(equalTo: headerRow.topAnchor, constant: 2),

            brandSubtitleLabel.leadingAnchor.constraint(equalTo: brandTitleLabel.leadingAnchor),
            brandSubtitleLabel.topAnchor.constraint(equalTo: brandTitleLabel.bottomAnchor, constant: 1),

            themeToggleButton.trailingAnchor.constraint(equalTo: headerRow.trailingAnchor),
            themeToggleButton.centerYAnchor.constraint(equalTo: headerRow.centerYAnchor),
            themeToggleButton.widthAnchor.constraint(equalToConstant: 32),
            themeToggleButton.heightAnchor.constraint(equalToConstant: 30)
        ])

        // 2. Active Project Card
        let projectCard = OllaSurfaceView()
        projectCard.translatesAutoresizingMaskIntoConstraints = false
        projectCard.fillColorProvider = { OllaTheme.cardBg }
        projectCard.borderColorProvider = { OllaTheme.border }
        projectCard.borderWidthValue = 1
        projectCard.cornerRadiusValue = 12
        themedSurfaces.append(projectCard)
        sidebarView.addSubview(projectCard)

        let activeProjectHeader = activeProjectHeaderLabel
        activeProjectHeader.translatesAutoresizingMaskIntoConstraints = false
        activeProjectHeader.font = NSFont.systemFont(ofSize: 10.5, weight: .bold)

        stackBadge.translatesAutoresizingMaskIntoConstraints = false
        badgeLabels.append(stackBadge)

        projectNameLabel.translatesAutoresizingMaskIntoConstraints = false
        projectNameLabel.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        projectNameLabel.lineBreakMode = .byTruncatingMiddle

        registerPill(openFolderButton)
        openFolderButton.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)

        workspacePathField.translatesAutoresizingMaskIntoConstraints = false
        workspacePathField.placeholderString = "/path/to/project"
        workspacePathField.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        workspacePathField.target = self
        workspacePathField.action = #selector(actionGoWorkspacePath)

        registerPill(workspaceGoButton)
        workspaceGoButton.font = NSFont.systemFont(ofSize: 11, weight: .semibold)

        recentProjectsPopup.translatesAutoresizingMaskIntoConstraints = false
        recentProjectsPopup.controlSize = .small
        recentProjectsPopup.target = self
        recentProjectsPopup.action = #selector(actionSelectRecentProject)

        projectCard.addSubview(activeProjectHeader)
        projectCard.addSubview(stackBadge)
        projectCard.addSubview(projectNameLabel)
        projectCard.addSubview(openFolderButton)
        projectCard.addSubview(workspacePathField)
        projectCard.addSubview(workspaceGoButton)
        projectCard.addSubview(recentProjectsPopup)

        NSLayoutConstraint.activate([
            projectCard.topAnchor.constraint(equalTo: headerRow.bottomAnchor, constant: 14),
            projectCard.leadingAnchor.constraint(equalTo: sidebarView.leadingAnchor, constant: 14),
            projectCard.trailingAnchor.constraint(equalTo: sidebarView.trailingAnchor, constant: -14),

            activeProjectHeader.topAnchor.constraint(equalTo: projectCard.topAnchor, constant: 11),
            activeProjectHeader.leadingAnchor.constraint(equalTo: projectCard.leadingAnchor, constant: 12),

            stackBadge.centerYAnchor.constraint(equalTo: activeProjectHeader.centerYAnchor),
            stackBadge.trailingAnchor.constraint(equalTo: projectCard.trailingAnchor, constant: -10),

            projectNameLabel.topAnchor.constraint(equalTo: activeProjectHeader.bottomAnchor, constant: 8),
            projectNameLabel.leadingAnchor.constraint(equalTo: projectCard.leadingAnchor, constant: 12),
            projectNameLabel.trailingAnchor.constraint(lessThanOrEqualTo: openFolderButton.leadingAnchor, constant: -8),

            openFolderButton.centerYAnchor.constraint(equalTo: projectNameLabel.centerYAnchor),
            openFolderButton.trailingAnchor.constraint(equalTo: projectCard.trailingAnchor, constant: -10),
            openFolderButton.heightAnchor.constraint(equalToConstant: 26),

            workspacePathField.topAnchor.constraint(equalTo: projectNameLabel.bottomAnchor, constant: 10),
            workspacePathField.leadingAnchor.constraint(equalTo: projectCard.leadingAnchor, constant: 12),
            workspacePathField.trailingAnchor.constraint(equalTo: workspaceGoButton.leadingAnchor, constant: -6),

            workspaceGoButton.centerYAnchor.constraint(equalTo: workspacePathField.centerYAnchor),
            workspaceGoButton.trailingAnchor.constraint(equalTo: projectCard.trailingAnchor, constant: -10),
            workspaceGoButton.widthAnchor.constraint(equalToConstant: 40),
            workspaceGoButton.heightAnchor.constraint(equalToConstant: 24),

            recentProjectsPopup.topAnchor.constraint(equalTo: workspacePathField.bottomAnchor, constant: 8),
            recentProjectsPopup.leadingAnchor.constraint(equalTo: projectCard.leadingAnchor, constant: 12),
            recentProjectsPopup.trailingAnchor.constraint(equalTo: projectCard.trailingAnchor, constant: -12),
            recentProjectsPopup.bottomAnchor.constraint(equalTo: projectCard.bottomAnchor, constant: -10)
        ])

        // 3. Ollama Status Card
        let ollamaCard = OllaSurfaceView()
        ollamaCard.translatesAutoresizingMaskIntoConstraints = false
        ollamaCard.fillColorProvider = { OllaTheme.cardBg }
        ollamaCard.borderColorProvider = { OllaTheme.border }
        ollamaCard.borderWidthValue = 1
        ollamaCard.cornerRadiusValue = 12
        themedSurfaces.append(ollamaCard)
        sidebarView.addSubview(ollamaCard)

        ollamaDotView.translatesAutoresizingMaskIntoConstraints = false
        ollamaDotView.wantsLayer = true
        ollamaDotView.layer?.cornerRadius = 5
        ollamaDotView.layer?.backgroundColor = OllaTheme.warning.cgColor

        ollamaStatusLabel.translatesAutoresizingMaskIntoConstraints = false
        ollamaStatusLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        ollamaStatusLabel.lineBreakMode = .byTruncatingTail

        registerPill(refreshOllamaButton)
        refreshOllamaButton.toolTip = "Refresh Ollama Status"
        registerPill(startOllamaButton)
        startOllamaButton.isHidden = true
        startOllamaButton.font = NSFont.systemFont(ofSize: 11, weight: .semibold)

        ollamaCard.addSubview(ollamaDotView)
        ollamaCard.addSubview(ollamaStatusLabel)
        ollamaCard.addSubview(refreshOllamaButton)
        ollamaCard.addSubview(startOllamaButton)

        NSLayoutConstraint.activate([
            ollamaCard.topAnchor.constraint(equalTo: projectCard.bottomAnchor, constant: 10),
            ollamaCard.leadingAnchor.constraint(equalTo: sidebarView.leadingAnchor, constant: 14),
            ollamaCard.trailingAnchor.constraint(equalTo: sidebarView.trailingAnchor, constant: -14),
            ollamaCard.heightAnchor.constraint(equalToConstant: 44),

            ollamaDotView.leadingAnchor.constraint(equalTo: ollamaCard.leadingAnchor, constant: 12),
            ollamaDotView.centerYAnchor.constraint(equalTo: ollamaCard.centerYAnchor),
            ollamaDotView.widthAnchor.constraint(equalToConstant: 10),
            ollamaDotView.heightAnchor.constraint(equalToConstant: 10),

            ollamaStatusLabel.leadingAnchor.constraint(equalTo: ollamaDotView.trailingAnchor, constant: 9),
            ollamaStatusLabel.centerYAnchor.constraint(equalTo: ollamaCard.centerYAnchor),
            ollamaStatusLabel.trailingAnchor.constraint(lessThanOrEqualTo: startOllamaButton.leadingAnchor, constant: -6),

            refreshOllamaButton.trailingAnchor.constraint(equalTo: ollamaCard.trailingAnchor, constant: -8),
            refreshOllamaButton.centerYAnchor.constraint(equalTo: ollamaCard.centerYAnchor),
            refreshOllamaButton.widthAnchor.constraint(equalToConstant: 28),
            refreshOllamaButton.heightAnchor.constraint(equalToConstant: 26),

            startOllamaButton.trailingAnchor.constraint(equalTo: refreshOllamaButton.leadingAnchor, constant: -6),
            startOllamaButton.centerYAnchor.constraint(equalTo: ollamaCard.centerYAnchor),
            startOllamaButton.heightAnchor.constraint(equalToConstant: 26)
        ])

        // 4. Modern Sidebar Pill Tabs
        sidebarTabsPill.translatesAutoresizingMaskIntoConstraints = false
        sidebarTabsPill.onSelect = { [weak self] _ in
            self?.updateSidebarTabVisibility()
        }
        segmentedPills.append(sidebarTabsPill)
        sidebarView.addSubview(sidebarTabsPill)

        let tabContainer = NSView()
        tabContainer.translatesAutoresizingMaskIntoConstraints = false
        sidebarView.addSubview(tabContainer)

        // 5. Sidebar Footer
        let footerRow = NSView()
        footerRow.translatesAutoresizingMaskIntoConstraints = false
        sidebarView.addSubview(footerRow)

        registerPill(settingsButton)
        versionBadge.translatesAutoresizingMaskIntoConstraints = false
        badgeLabels.append(versionBadge)

        footerRow.addSubview(settingsButton)
        footerRow.addSubview(versionBadge)

        NSLayoutConstraint.activate([
            sidebarTabsPill.topAnchor.constraint(equalTo: ollamaCard.bottomAnchor, constant: 12),
            sidebarTabsPill.leadingAnchor.constraint(equalTo: sidebarView.leadingAnchor, constant: 14),
            sidebarTabsPill.trailingAnchor.constraint(equalTo: sidebarView.trailingAnchor, constant: -14),
            sidebarTabsPill.heightAnchor.constraint(equalToConstant: 34),

            tabContainer.topAnchor.constraint(equalTo: sidebarTabsPill.bottomAnchor, constant: 10),
            tabContainer.leadingAnchor.constraint(equalTo: sidebarView.leadingAnchor, constant: 14),
            tabContainer.trailingAnchor.constraint(equalTo: sidebarView.trailingAnchor, constant: -14),
            tabContainer.bottomAnchor.constraint(equalTo: footerRow.topAnchor, constant: -10),

            footerRow.leadingAnchor.constraint(equalTo: sidebarView.leadingAnchor, constant: 14),
            footerRow.trailingAnchor.constraint(equalTo: sidebarView.trailingAnchor, constant: -14),
            footerRow.bottomAnchor.constraint(equalTo: sidebarView.bottomAnchor, constant: -12),
            footerRow.heightAnchor.constraint(equalToConstant: 32),

            settingsButton.leadingAnchor.constraint(equalTo: footerRow.leadingAnchor),
            settingsButton.centerYAnchor.constraint(equalTo: footerRow.centerYAnchor),
            settingsButton.heightAnchor.constraint(equalToConstant: 28),

            versionBadge.trailingAnchor.constraint(equalTo: footerRow.trailingAnchor),
            versionBadge.centerYAnchor.constraint(equalTo: footerRow.centerYAnchor)
        ])

        buildFilesPane(in: tabContainer)
        buildHistoryPane(in: tabContainer)
        buildModelsPane(in: tabContainer)
        updateSidebarTabVisibility()
    }

    private func wrapListInCard(_ scroll: NSScrollView) -> OllaSurfaceView {
        let card = OllaSurfaceView()
        card.translatesAutoresizingMaskIntoConstraints = false
        card.fillColorProvider = { OllaTheme.cardBg }
        card.borderColorProvider = { OllaTheme.border }
        card.borderWidthValue = 1
        card.cornerRadiusValue = 10
        themedSurfaces.append(card)

        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        card.addSubview(scroll)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: card.topAnchor, constant: 4),
            scroll.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 4),
            scroll.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -4),
            scroll.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -4)
        ])
        return card
    }

    private func buildFilesPane(in container: NSView) {
        filesPane.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(filesPane)
        pinEdges(filesPane, to: container)

        registerPill(newFileButton)
        registerPill(newFolderButton)
        registerPill(refreshFilesButton)

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("FileCol"))
        col.title = "Project Files"
        fileOutlineView.addTableColumn(col)
        fileOutlineView.outlineTableColumn = col
        fileOutlineView.headerView = nil
        fileOutlineView.backgroundColor = .clear
        fileOutlineView.rowHeight = 28
        fileOutlineView.dataSource = self
        fileOutlineView.delegate = self
        fileOutlineView.target = self
        fileOutlineView.action = #selector(actionClickFileTree)
        fileOutlineView.menu = buildFileTreeContextMenu()

        let scroll = NSScrollView()
        scroll.documentView = fileOutlineView
        let listCard = wrapListInCard(scroll)

        filesPane.addSubview(newFileButton)
        filesPane.addSubview(newFolderButton)
        filesPane.addSubview(refreshFilesButton)
        filesPane.addSubview(listCard)

        NSLayoutConstraint.activate([
            newFileButton.topAnchor.constraint(equalTo: filesPane.topAnchor),
            newFileButton.leadingAnchor.constraint(equalTo: filesPane.leadingAnchor),
            newFileButton.heightAnchor.constraint(equalToConstant: 28),

            newFolderButton.centerYAnchor.constraint(equalTo: newFileButton.centerYAnchor),
            newFolderButton.leadingAnchor.constraint(equalTo: newFileButton.trailingAnchor, constant: 6),
            newFolderButton.heightAnchor.constraint(equalToConstant: 28),

            refreshFilesButton.centerYAnchor.constraint(equalTo: newFileButton.centerYAnchor),
            refreshFilesButton.trailingAnchor.constraint(equalTo: filesPane.trailingAnchor),
            refreshFilesButton.widthAnchor.constraint(equalToConstant: 30),
            refreshFilesButton.heightAnchor.constraint(equalToConstant: 28),

            listCard.topAnchor.constraint(equalTo: newFileButton.bottomAnchor, constant: 8),
            listCard.leadingAnchor.constraint(equalTo: filesPane.leadingAnchor),
            listCard.trailingAnchor.constraint(equalTo: filesPane.trailingAnchor),
            listCard.bottomAnchor.constraint(equalTo: filesPane.bottomAnchor)
        ])
    }

    private func buildFileTreeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Open in Code Editor", action: #selector(actionContextOpenFile), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Rename...", action: #selector(actionContextRenameFile), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Reveal in Finder", action: #selector(actionContextRevealFile), keyEquivalent: "").target = self
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "Delete", action: #selector(actionContextDeleteFile), keyEquivalent: "").target = self
        return menu
    }

    private func buildHistoryPane(in container: NSView) {
        historyPane.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(historyPane)
        pinEdges(historyPane, to: container)

        registerPill(newAgentButton)
        registerPill(newChatButton)

        historySearchField.translatesAutoresizingMaskIntoConstraints = false
        historySearchField.placeholderString = "Search tasks & chats..."
        historySearchField.controlSize = .regular
        historySearchField.target = self
        historySearchField.action = #selector(actionFilterHistory)

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("ChatCol"))
        col.title = "History"
        historyTableView.addTableColumn(col)
        historyTableView.headerView = nil
        historyTableView.backgroundColor = .clear
        historyTableView.rowHeight = 50
        historyTableView.dataSource = self
        historyTableView.delegate = self
        historyTableView.target = self
        historyTableView.action = #selector(actionSelectHistoryRow)
        historyTableView.menu = buildHistoryContextMenu()

        let scroll = NSScrollView()
        scroll.documentView = historyTableView
        let listCard = wrapListInCard(scroll)

        historyPane.addSubview(newAgentButton)
        historyPane.addSubview(newChatButton)
        historyPane.addSubview(historySearchField)
        historyPane.addSubview(listCard)

        NSLayoutConstraint.activate([
            newAgentButton.topAnchor.constraint(equalTo: historyPane.topAnchor),
            newAgentButton.leadingAnchor.constraint(equalTo: historyPane.leadingAnchor),
            newAgentButton.heightAnchor.constraint(equalToConstant: 28),

            newChatButton.centerYAnchor.constraint(equalTo: newAgentButton.centerYAnchor),
            newChatButton.leadingAnchor.constraint(equalTo: newAgentButton.trailingAnchor, constant: 6),
            newChatButton.heightAnchor.constraint(equalToConstant: 28),

            historySearchField.topAnchor.constraint(equalTo: newAgentButton.bottomAnchor, constant: 8),
            historySearchField.leadingAnchor.constraint(equalTo: historyPane.leadingAnchor),
            historySearchField.trailingAnchor.constraint(equalTo: historyPane.trailingAnchor),

            listCard.topAnchor.constraint(equalTo: historySearchField.bottomAnchor, constant: 8),
            listCard.leadingAnchor.constraint(equalTo: historyPane.leadingAnchor),
            listCard.trailingAnchor.constraint(equalTo: historyPane.trailingAnchor),
            listCard.bottomAnchor.constraint(equalTo: historyPane.bottomAnchor)
        ])
    }

    private func buildHistoryContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Pin / Unpin", action: #selector(actionContextPinChat), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Rename...", action: #selector(actionContextRenameChat), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Export Markdown...", action: #selector(actionContextExportChat), keyEquivalent: "").target = self
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "Delete", action: #selector(actionContextDeleteChat), keyEquivalent: "").target = self
        return menu
    }

    private func buildModelsPane(in container: NSView) {
        modelsPane.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(modelsPane)
        pinEdges(modelsPane, to: container)

        pullModelField.translatesAutoresizingMaskIntoConstraints = false
        pullModelField.placeholderString = "e.g. qwen2.5-coder:7b"
        pullModelField.target = self
        pullModelField.action = #selector(actionPullModel)

        registerPill(pullModelButton)

        pullProgressBar.translatesAutoresizingMaskIntoConstraints = false
        pullProgressBar.style = .bar
        pullProgressBar.minValue = 0
        pullProgressBar.maxValue = 1
        pullProgressBar.isIndeterminate = false
        pullProgressBar.isHidden = true

        pullStatusLabel.translatesAutoresizingMaskIntoConstraints = false
        pullStatusLabel.font = NSFont.systemFont(ofSize: 11)
        pullStatusLabel.lineBreakMode = .byTruncatingTail

        // Quick-pull chips (2 rows x 2 modern pills)
        let chipsStack = NSStackView()
        chipsStack.translatesAutoresizingMaskIntoConstraints = false
        chipsStack.orientation = .vertical
        chipsStack.spacing = 5
        chipsStack.alignment = .leading

        for rowIdx in stride(from: 0, to: OllaConstants.quickPullModels.count, by: 2) {
            let rowStack = NSStackView()
            rowStack.orientation = .horizontal
            rowStack.spacing = 5
            for offset in 0..<2 where rowIdx + offset < OllaConstants.quickPullModels.count {
                let modelName = OllaConstants.quickPullModels[rowIdx + offset]
                let chip = OllaPillButton(title: modelName, variant: .secondary, target: self, action: #selector(actionQuickPullChip(_:)))
                chip.font = NSFont.monospacedSystemFont(ofSize: 10, weight: .medium)
                chip.cornerRadiusValue = 6
                registerPill(chip)
                rowStack.addArrangedSubview(chip)
            }
            chipsStack.addArrangedSubview(rowStack)
        }

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("ModelCol"))
        col.title = "Installed Models"
        modelsTableView.addTableColumn(col)
        modelsTableView.headerView = nil
        modelsTableView.backgroundColor = .clear
        modelsTableView.rowHeight = 46
        modelsTableView.dataSource = self
        modelsTableView.delegate = self

        let scroll = NSScrollView()
        scroll.documentView = modelsTableView
        let listCard = wrapListInCard(scroll)

        modelsPane.addSubview(pullModelField)
        modelsPane.addSubview(pullModelButton)
        modelsPane.addSubview(pullProgressBar)
        modelsPane.addSubview(pullStatusLabel)
        modelsPane.addSubview(chipsStack)
        modelsPane.addSubview(listCard)

        NSLayoutConstraint.activate([
            pullModelField.topAnchor.constraint(equalTo: modelsPane.topAnchor),
            pullModelField.leadingAnchor.constraint(equalTo: modelsPane.leadingAnchor),
            pullModelField.trailingAnchor.constraint(equalTo: pullModelButton.leadingAnchor, constant: -6),

            pullModelButton.centerYAnchor.constraint(equalTo: pullModelField.centerYAnchor),
            pullModelButton.trailingAnchor.constraint(equalTo: modelsPane.trailingAnchor),
            pullModelButton.widthAnchor.constraint(equalToConstant: 52),
            pullModelButton.heightAnchor.constraint(equalToConstant: 26),

            pullProgressBar.topAnchor.constraint(equalTo: pullModelField.bottomAnchor, constant: 6),
            pullProgressBar.leadingAnchor.constraint(equalTo: modelsPane.leadingAnchor),
            pullProgressBar.trailingAnchor.constraint(equalTo: modelsPane.trailingAnchor),

            pullStatusLabel.topAnchor.constraint(equalTo: pullProgressBar.bottomAnchor, constant: 2),
            pullStatusLabel.leadingAnchor.constraint(equalTo: modelsPane.leadingAnchor),
            pullStatusLabel.trailingAnchor.constraint(equalTo: modelsPane.trailingAnchor),

            chipsStack.topAnchor.constraint(equalTo: pullStatusLabel.bottomAnchor, constant: 6),
            chipsStack.leadingAnchor.constraint(equalTo: modelsPane.leadingAnchor),
            chipsStack.trailingAnchor.constraint(equalTo: modelsPane.trailingAnchor),

            listCard.topAnchor.constraint(equalTo: chipsStack.bottomAnchor, constant: 10),
            listCard.leadingAnchor.constraint(equalTo: modelsPane.leadingAnchor),
            listCard.trailingAnchor.constraint(equalTo: modelsPane.trailingAnchor),
            listCard.bottomAnchor.constraint(equalTo: modelsPane.bottomAnchor)
        ])
    }

    // MARK: - Main Stage (Topbar + Alert + Center Chat/Agent + Right IDE Workbench)

    private func buildMainStage(in parent: NSView) {
        topbarView.translatesAutoresizingMaskIntoConstraints = false
        topbarView.fillColorProvider = { OllaTheme.sidebarBg }
        topbarView.borderColorProvider = { OllaTheme.border }
        topbarView.borderWidthValue = 1
        themedSurfaces.append(topbarView)
        parent.addSubview(topbarView)

        modePill.translatesAutoresizingMaskIntoConstraints = false
        modePill.selectedIndex = currentMode == "chat" ? 1 : 0
        modePill.onSelect = { [weak self] idx in
            self?.switchMode(to: idx == 1 ? "chat" : "agent")
        }
        segmentedPills.append(modePill)

        modelPopup.translatesAutoresizingMaskIntoConstraints = false
        modelPopup.controlSize = .regular
        modelPopup.target = self
        modelPopup.action = #selector(actionSelectModel)

        autoRunCheckbox.translatesAutoresizingMaskIntoConstraints = false
        autoRunCheckbox.state = storage.getSettings().autoRunTools ? .on : .off
        autoRunCheckbox.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        autoRunCheckbox.target = self
        autoRunCheckbox.action = #selector(actionToggleAutoRun)

        registerPill(exportMarkdownButton)
        registerPill(toggleWorkbenchButton)

        topbarView.addSubview(modePill)
        topbarView.addSubview(modelPopup)
        topbarView.addSubview(autoRunCheckbox)
        topbarView.addSubview(exportMarkdownButton)
        topbarView.addSubview(toggleWorkbenchButton)

        NSLayoutConstraint.activate([
            topbarView.topAnchor.constraint(equalTo: parent.topAnchor),
            topbarView.leadingAnchor.constraint(equalTo: sidebarView.trailingAnchor),
            topbarView.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            topbarView.heightAnchor.constraint(equalToConstant: 60),

            modePill.leadingAnchor.constraint(equalTo: topbarView.leadingAnchor, constant: 18),
            modePill.centerYAnchor.constraint(equalTo: topbarView.centerYAnchor, constant: 4),
            modePill.heightAnchor.constraint(equalToConstant: 34),

            modelPopup.leadingAnchor.constraint(equalTo: modePill.trailingAnchor, constant: 14),
            modelPopup.centerYAnchor.constraint(equalTo: modePill.centerYAnchor),
            modelPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 180),
            modelPopup.widthAnchor.constraint(lessThanOrEqualToConstant: 250),

            autoRunCheckbox.leadingAnchor.constraint(equalTo: modelPopup.trailingAnchor, constant: 14),
            autoRunCheckbox.centerYAnchor.constraint(equalTo: modePill.centerYAnchor),

            toggleWorkbenchButton.trailingAnchor.constraint(equalTo: topbarView.trailingAnchor, constant: -18),
            toggleWorkbenchButton.centerYAnchor.constraint(equalTo: modePill.centerYAnchor),
            toggleWorkbenchButton.heightAnchor.constraint(equalToConstant: 30),

            exportMarkdownButton.trailingAnchor.constraint(equalTo: toggleWorkbenchButton.leadingAnchor, constant: -8),
            exportMarkdownButton.centerYAnchor.constraint(equalTo: modePill.centerYAnchor),
            exportMarkdownButton.heightAnchor.constraint(equalToConstant: 30)
        ])

        // Alert Banner
        alertBannerView.translatesAutoresizingMaskIntoConstraints = false
        alertBannerView.fillColorProvider = { OllaTheme.warning.withAlphaComponent(0.16) }
        alertBannerView.borderColorProvider = { OllaTheme.warning.withAlphaComponent(0.55) }
        alertBannerView.borderWidthValue = 1
        alertBannerView.isHidden = true
        themedSurfaces.append(alertBannerView)
        parent.addSubview(alertBannerView)

        alertBannerLabel.translatesAutoresizingMaskIntoConstraints = false
        alertBannerLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        alertBannerLabel.lineBreakMode = .byTruncatingTail

        registerPill(alertBannerDismissButton)

        alertBannerView.addSubview(alertBannerLabel)
        alertBannerView.addSubview(alertBannerDismissButton)

        alertBannerHeightConstraint = alertBannerView.heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            alertBannerView.topAnchor.constraint(equalTo: topbarView.bottomAnchor),
            alertBannerView.leadingAnchor.constraint(equalTo: sidebarView.trailingAnchor),
            alertBannerView.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            alertBannerHeightConstraint,

            alertBannerLabel.leadingAnchor.constraint(equalTo: alertBannerView.leadingAnchor, constant: 18),
            alertBannerLabel.centerYAnchor.constraint(equalTo: alertBannerView.centerYAnchor),
            alertBannerLabel.trailingAnchor.constraint(lessThanOrEqualTo: alertBannerDismissButton.leadingAnchor, constant: -8),

            alertBannerDismissButton.trailingAnchor.constraint(equalTo: alertBannerView.trailingAnchor, constant: -14),
            alertBannerDismissButton.centerYAnchor.constraint(equalTo: alertBannerView.centerYAnchor),
            alertBannerDismissButton.widthAnchor.constraint(equalToConstant: 26),
            alertBannerDismissButton.heightAnchor.constraint(equalToConstant: 24)
        ])

        // Center Column + Right Workbench
        centerColumnView.translatesAutoresizingMaskIntoConstraints = false
        centerColumnView.fillColorProvider = { OllaTheme.windowBg }
        themedSurfaces.append(centerColumnView)
        parent.addSubview(centerColumnView)

        workbenchView.translatesAutoresizingMaskIntoConstraints = false
        workbenchView.fillColorProvider = { OllaTheme.sidebarBg }
        workbenchView.borderColorProvider = { OllaTheme.border }
        workbenchView.borderWidthValue = 1
        themedSurfaces.append(workbenchView)
        parent.addSubview(workbenchView)

        workbenchWidthConstraint = workbenchView.widthAnchor.constraint(equalToConstant: 460)

        NSLayoutConstraint.activate([
            centerColumnView.topAnchor.constraint(equalTo: alertBannerView.bottomAnchor),
            centerColumnView.leadingAnchor.constraint(equalTo: sidebarView.trailingAnchor),
            centerColumnView.trailingAnchor.constraint(equalTo: workbenchView.leadingAnchor),
            centerColumnView.bottomAnchor.constraint(equalTo: parent.bottomAnchor),

            workbenchView.topAnchor.constraint(equalTo: alertBannerView.bottomAnchor),
            workbenchView.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            workbenchView.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
            workbenchWidthConstraint
        ])

        buildCenterColumn()
        buildWorkbench()
    }

    private func buildCenterColumn() {
        // Modern Welcome Empty State
        welcomeContainerView.translatesAutoresizingMaskIntoConstraints = false
        centerColumnView.addSubview(welcomeContainerView)

        let heroLogo = NSImageView()
        heroLogo.translatesAutoresizingMaskIntoConstraints = false
        heroLogo.image = OllaImageIO.loadBundledLogo(maxPixelSize: 128)
        heroLogo.imageScaling = .scaleProportionallyUpOrDown
        heroLogo.wantsLayer = true
        heroLogo.layer?.cornerRadius = 16
        heroLogo.layer?.masksToBounds = true

        welcomeBadge.translatesAutoresizingMaskIntoConstraints = false
        badgeLabels.append(welcomeBadge)

        welcomeTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        welcomeTitleLabel.font = NSFont.systemFont(ofSize: 28, weight: .bold)
        welcomeTitleLabel.alignment = .center

        welcomeSubtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        welcomeSubtitleLabel.font = NSFont.systemFont(ofSize: 13.5, weight: .regular)
        welcomeSubtitleLabel.alignment = .center

        let cardsStack = NSStackView()
        cardsStack.translatesAutoresizingMaskIntoConstraints = false
        cardsStack.orientation = .horizontal
        cardsStack.spacing = 14
        cardsStack.distribution = .fillEqually

        let card1 = OllaStarterCardView(
            icon: "🔍",
            title: "Analyze Project",
            description: "Inspect architecture, stack, files & spot bugs",
            accent: OllaTheme.accent
        )
        card1.onClick = { [weak self] in self?.triggerStarterCard(1) }

        let card2 = OllaStarterCardView(
            icon: "🏗️",
            title: "Build Software",
            description: "Create files, edit code & run tests locally",
            accent: OllaTheme.accentPurple
        )
        card2.onClick = { [weak self] in self?.triggerStarterCard(2) }

        let card3 = OllaStarterCardView(
            icon: "💬",
            title: "Offline Chat",
            description: "Fast private Q&A with your Ollama models",
            accent: OllaTheme.accentTeal
        )
        card3.onClick = { [weak self] in self?.triggerStarterCard(3) }

        starterCards.append(contentsOf: [card1, card2, card3])
        cardsStack.addArrangedSubview(card1)
        cardsStack.addArrangedSubview(card2)
        cardsStack.addArrangedSubview(card3)

        welcomeContainerView.addSubview(heroLogo)
        welcomeContainerView.addSubview(welcomeBadge)
        welcomeContainerView.addSubview(welcomeTitleLabel)
        welcomeContainerView.addSubview(welcomeSubtitleLabel)
        welcomeContainerView.addSubview(cardsStack)

        NSLayoutConstraint.activate([
            heroLogo.centerXAnchor.constraint(equalTo: welcomeContainerView.centerXAnchor),
            heroLogo.centerYAnchor.constraint(equalTo: welcomeContainerView.centerYAnchor, constant: -145),
            heroLogo.widthAnchor.constraint(equalToConstant: 64),
            heroLogo.heightAnchor.constraint(equalToConstant: 64),

            welcomeBadge.topAnchor.constraint(equalTo: heroLogo.bottomAnchor, constant: 14),
            welcomeBadge.centerXAnchor.constraint(equalTo: welcomeContainerView.centerXAnchor),

            welcomeTitleLabel.topAnchor.constraint(equalTo: welcomeBadge.bottomAnchor, constant: 12),
            welcomeTitleLabel.centerXAnchor.constraint(equalTo: welcomeContainerView.centerXAnchor),

            welcomeSubtitleLabel.topAnchor.constraint(equalTo: welcomeTitleLabel.bottomAnchor, constant: 8),
            welcomeSubtitleLabel.centerXAnchor.constraint(equalTo: welcomeContainerView.centerXAnchor),
            welcomeSubtitleLabel.widthAnchor.constraint(lessThanOrEqualTo: welcomeContainerView.widthAnchor, constant: -48),

            cardsStack.topAnchor.constraint(equalTo: welcomeSubtitleLabel.bottomAnchor, constant: 28),
            cardsStack.leadingAnchor.constraint(equalTo: welcomeContainerView.leadingAnchor, constant: 32),
            cardsStack.trailingAnchor.constraint(equalTo: welcomeContainerView.trailingAnchor, constant: -32),
            cardsStack.heightAnchor.constraint(equalToConstant: 126)
        ])

        // Modern Chat & Agent Bubble Transcript ScrollView
        transcriptScrollView.translatesAutoresizingMaskIntoConstraints = false
        transcriptScrollView.hasVerticalScroller = true
        transcriptScrollView.borderType = .noBorder
        transcriptScrollView.drawsBackground = false

        transcriptDocView.translatesAutoresizingMaskIntoConstraints = false
        transcriptStack.translatesAutoresizingMaskIntoConstraints = false
        transcriptStack.orientation = .vertical
        transcriptStack.spacing = 14
        transcriptStack.alignment = .leading
        transcriptDocView.addSubview(transcriptStack)

        transcriptScrollView.documentView = transcriptDocView
        centerColumnView.addSubview(transcriptScrollView)

        NSLayoutConstraint.activate([
            transcriptDocView.leadingAnchor.constraint(equalTo: transcriptScrollView.contentView.leadingAnchor),
            transcriptDocView.trailingAnchor.constraint(equalTo: transcriptScrollView.contentView.trailingAnchor),
            transcriptDocView.topAnchor.constraint(equalTo: transcriptScrollView.contentView.topAnchor),

            transcriptStack.topAnchor.constraint(equalTo: transcriptDocView.topAnchor, constant: 18),
            transcriptStack.leadingAnchor.constraint(equalTo: transcriptDocView.leadingAnchor, constant: 22),
            transcriptStack.trailingAnchor.constraint(equalTo: transcriptDocView.trailingAnchor, constant: -22),
            transcriptStack.bottomAnchor.constraint(equalTo: transcriptDocView.bottomAnchor, constant: -18)
        ])

        // Floating Modern Composer Card
        let composerCard = OllaSurfaceView()
        composerCard.translatesAutoresizingMaskIntoConstraints = false
        composerCard.fillColorProvider = { OllaTheme.cardBg }
        composerCard.borderColorProvider = { OllaTheme.borderStrong }
        composerCard.borderWidthValue = 1
        composerCard.cornerRadiusValue = 16
        themedSurfaces.append(composerCard)
        centerColumnView.addSubview(composerCard)

        attachmentBarStack.translatesAutoresizingMaskIntoConstraints = false
        attachmentBarStack.orientation = .horizontal
        attachmentBarStack.spacing = 6
        attachmentBarStack.alignment = .centerY
        attachmentBarHeightConstraint = attachmentBarStack.heightAnchor.constraint(equalToConstant: 0)

        registerPill(attachButton)
        attachButton.toolTip = "Attach File or Screenshot"

        promptScrollView.translatesAutoresizingMaskIntoConstraints = false
        promptScrollView.hasVerticalScroller = true
        promptScrollView.borderType = .noBorder
        promptScrollView.drawsBackground = false

        promptTextView.isRichText = false
        promptTextView.font = NSFont.systemFont(ofSize: 14)
        promptTextView.drawsBackground = false
        promptTextView.isAutomaticQuoteSubstitutionEnabled = false
        promptTextView.isAutomaticDashSubstitutionEnabled = false
        promptTextView.textContainerInset = NSSize(width: 4, height: 8)
        promptTextView.autoresizingMask = [.width]
        promptTextView.textContainer?.widthTracksTextView = true
        promptTextView.onSubmit = { [weak self] in
            self?.sendCurrentPrompt()
        }
        promptTextView.onTextChanged = { [weak self] in
            guard let self = self else { return }
            self.promptPlaceholderLabel.isHidden = !self.promptTextView.string.isEmpty
        }
        promptScrollView.documentView = promptTextView

        promptPlaceholderLabel.translatesAutoresizingMaskIntoConstraints = false
        promptPlaceholderLabel.font = NSFont.systemFont(ofSize: 14)
        promptPlaceholderLabel.isSelectable = false

        registerPill(sendButton)
        sendButton.cornerRadiusValue = 10
        registerPill(stopButton)
        stopButton.cornerRadiusValue = 10
        stopButton.isHidden = true

        composerFooterProjectLabel.translatesAutoresizingMaskIntoConstraints = false
        composerFooterProjectLabel.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        composerFooterProjectLabel.lineBreakMode = .byTruncatingHead

        composerFooterStatusLabel.translatesAutoresizingMaskIntoConstraints = false
        composerFooterStatusLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        composerFooterStatusLabel.alignment = .right

        composerProjectBar.translatesAutoresizingMaskIntoConstraints = false
        composerProjectBar.fillColorProvider = { OllaTheme.elevatedBg }
        composerProjectBar.borderColorProvider = { OllaTheme.border }
        composerProjectBar.borderWidthValue = 1
        composerProjectBar.cornerRadiusValue = 9
        themedSurfaces.append(composerProjectBar)

        composerProjectBadge.translatesAutoresizingMaskIntoConstraints = false
        badgeLabels.append(composerProjectBadge)
        registerPill(composerAddFolderButton)
        composerAddFolderButton.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        composerAddFolderButton.cornerRadiusValue = 7

        let dragHint = composerDragHintLabel
        dragHint.translatesAutoresizingMaskIntoConstraints = false
        dragHint.font = NSFont.systemFont(ofSize: 11)
        dragHint.textColor = OllaTheme.textSecondary

        composerProjectBar.addSubview(composerProjectBadge)
        composerProjectBar.addSubview(dragHint)
        composerProjectBar.addSubview(composerAddFolderButton)

        NSLayoutConstraint.activate([
            composerProjectBadge.leadingAnchor.constraint(equalTo: composerProjectBar.leadingAnchor, constant: 8),
            composerProjectBadge.centerYAnchor.constraint(equalTo: composerProjectBar.centerYAnchor),

            dragHint.leadingAnchor.constraint(equalTo: composerProjectBadge.trailingAnchor, constant: 10),
            dragHint.centerYAnchor.constraint(equalTo: composerProjectBar.centerYAnchor),
            dragHint.trailingAnchor.constraint(lessThanOrEqualTo: composerAddFolderButton.leadingAnchor, constant: -8),

            composerAddFolderButton.trailingAnchor.constraint(equalTo: composerProjectBar.trailingAnchor, constant: -6),
            composerAddFolderButton.centerYAnchor.constraint(equalTo: composerProjectBar.centerYAnchor),
            composerAddFolderButton.heightAnchor.constraint(equalToConstant: 24)
        ])

        composerCard.addSubview(composerProjectBar)
        composerCard.addSubview(attachmentBarStack)
        composerCard.addSubview(attachButton)
        composerCard.addSubview(promptScrollView)
        composerCard.addSubview(promptPlaceholderLabel)
        composerCard.addSubview(sendButton)
        composerCard.addSubview(stopButton)
        composerCard.addSubview(composerFooterProjectLabel)
        composerCard.addSubview(composerFooterStatusLabel)

        NSLayoutConstraint.activate([
            welcomeContainerView.topAnchor.constraint(equalTo: centerColumnView.topAnchor),
            welcomeContainerView.leadingAnchor.constraint(equalTo: centerColumnView.leadingAnchor),
            welcomeContainerView.trailingAnchor.constraint(equalTo: centerColumnView.trailingAnchor),
            welcomeContainerView.bottomAnchor.constraint(equalTo: composerCard.topAnchor, constant: -14),

            transcriptScrollView.topAnchor.constraint(equalTo: centerColumnView.topAnchor),
            transcriptScrollView.leadingAnchor.constraint(equalTo: centerColumnView.leadingAnchor),
            transcriptScrollView.trailingAnchor.constraint(equalTo: centerColumnView.trailingAnchor),
            transcriptScrollView.bottomAnchor.constraint(equalTo: composerCard.topAnchor, constant: -14),

            composerCard.leadingAnchor.constraint(equalTo: centerColumnView.leadingAnchor, constant: 20),
            composerCard.trailingAnchor.constraint(equalTo: centerColumnView.trailingAnchor, constant: -20),
            composerCard.bottomAnchor.constraint(equalTo: centerColumnView.bottomAnchor, constant: -16),

            composerProjectBar.topAnchor.constraint(equalTo: composerCard.topAnchor, constant: 10),
            composerProjectBar.leadingAnchor.constraint(equalTo: composerCard.leadingAnchor, constant: 12),
            composerProjectBar.trailingAnchor.constraint(equalTo: composerCard.trailingAnchor, constant: -12),
            composerProjectBar.heightAnchor.constraint(equalToConstant: 34),

            attachmentBarStack.topAnchor.constraint(equalTo: composerProjectBar.bottomAnchor, constant: 6),
            attachmentBarStack.leadingAnchor.constraint(equalTo: composerCard.leadingAnchor, constant: 14),
            attachmentBarStack.trailingAnchor.constraint(equalTo: composerCard.trailingAnchor, constant: -14),
            attachmentBarHeightConstraint,

            attachButton.leadingAnchor.constraint(equalTo: composerCard.leadingAnchor, constant: 12),
            attachButton.topAnchor.constraint(equalTo: attachmentBarStack.bottomAnchor, constant: 8),
            attachButton.widthAnchor.constraint(equalToConstant: 34),
            attachButton.heightAnchor.constraint(equalToConstant: 32),

            promptScrollView.topAnchor.constraint(equalTo: attachmentBarStack.bottomAnchor, constant: 4),
            promptScrollView.leadingAnchor.constraint(equalTo: attachButton.trailingAnchor, constant: 8),
            promptScrollView.trailingAnchor.constraint(equalTo: sendButton.leadingAnchor, constant: -10),
            promptScrollView.heightAnchor.constraint(equalToConstant: 82),

            promptPlaceholderLabel.topAnchor.constraint(equalTo: promptScrollView.topAnchor, constant: 8),
            promptPlaceholderLabel.leadingAnchor.constraint(equalTo: promptScrollView.leadingAnchor, constant: 9),
            promptPlaceholderLabel.trailingAnchor.constraint(lessThanOrEqualTo: promptScrollView.trailingAnchor, constant: -6),

            sendButton.trailingAnchor.constraint(equalTo: composerCard.trailingAnchor, constant: -14),
            sendButton.topAnchor.constraint(equalTo: attachmentBarStack.bottomAnchor, constant: 8),
            sendButton.widthAnchor.constraint(equalToConstant: 78),
            sendButton.heightAnchor.constraint(equalToConstant: 34),

            stopButton.trailingAnchor.constraint(equalTo: composerCard.trailingAnchor, constant: -14),
            stopButton.topAnchor.constraint(equalTo: attachmentBarStack.bottomAnchor, constant: 8),
            stopButton.widthAnchor.constraint(equalToConstant: 78),
            stopButton.heightAnchor.constraint(equalToConstant: 34),

            composerFooterProjectLabel.topAnchor.constraint(equalTo: promptScrollView.bottomAnchor, constant: 6),
            composerFooterProjectLabel.leadingAnchor.constraint(equalTo: composerCard.leadingAnchor, constant: 14),
            composerFooterProjectLabel.trailingAnchor.constraint(lessThanOrEqualTo: composerFooterStatusLabel.leadingAnchor, constant: -10),
            composerFooterProjectLabel.bottomAnchor.constraint(equalTo: composerCard.bottomAnchor, constant: -10),

            composerFooterStatusLabel.centerYAnchor.constraint(equalTo: composerFooterProjectLabel.centerYAnchor),
            composerFooterStatusLabel.trailingAnchor.constraint(equalTo: composerCard.trailingAnchor, constant: -14)
        ])
    }

    // MARK: - Right IDE Workbench (Code Editor + Terminal)

    private func buildWorkbench() {
        let header = NSView()
        header.translatesAutoresizingMaskIntoConstraints = false
        workbenchView.addSubview(header)

        workbenchPill.translatesAutoresizingMaskIntoConstraints = false
        workbenchPill.onSelect = { [weak self] _ in
            self?.updateWorkbenchTabVisibility()
        }
        segmentedPills.append(workbenchPill)

        registerPill(closeWorkbenchButton)

        header.addSubview(workbenchPill)
        header.addSubview(closeWorkbenchButton)

        let body = NSView()
        body.translatesAutoresizingMaskIntoConstraints = false
        workbenchView.addSubview(body)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: workbenchView.topAnchor, constant: 12),
            header.leadingAnchor.constraint(equalTo: workbenchView.leadingAnchor, constant: 14),
            header.trailingAnchor.constraint(equalTo: workbenchView.trailingAnchor, constant: -14),
            header.heightAnchor.constraint(equalToConstant: 34),

            workbenchPill.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            workbenchPill.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            workbenchPill.heightAnchor.constraint(equalToConstant: 32),

            closeWorkbenchButton.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            closeWorkbenchButton.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            closeWorkbenchButton.widthAnchor.constraint(equalToConstant: 28),
            closeWorkbenchButton.heightAnchor.constraint(equalToConstant: 28),

            body.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 10),
            body.leadingAnchor.constraint(equalTo: workbenchView.leadingAnchor, constant: 14),
            body.trailingAnchor.constraint(equalTo: workbenchView.trailingAnchor, constant: -14),
            body.bottomAnchor.constraint(equalTo: workbenchView.bottomAnchor, constant: -14)
        ])

        // Editor Pane
        editorPaneView.translatesAutoresizingMaskIntoConstraints = false
        body.addSubview(editorPaneView)
        pinEdges(editorPaneView, to: body)

        editorTabsStack.translatesAutoresizingMaskIntoConstraints = false
        editorTabsStack.orientation = .horizontal
        editorTabsStack.spacing = 6
        editorTabsStack.alignment = .centerY

        editorTabsScrollView.translatesAutoresizingMaskIntoConstraints = false
        editorTabsScrollView.hasHorizontalScroller = true
        editorTabsScrollView.autohidesScrollers = true
        editorTabsScrollView.borderType = .noBorder
        editorTabsScrollView.drawsBackground = false
        editorTabsScrollView.documentView = editorTabsStack

        editorActiveFileLabel.translatesAutoresizingMaskIntoConstraints = false
        editorActiveFileLabel.font = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .medium)
        editorActiveFileLabel.lineBreakMode = .byTruncatingMiddle

        registerPill(editorSaveButton)
        editorSaveButton.isEnabled = false

        let editorCard = OllaSurfaceView()
        editorCard.translatesAutoresizingMaskIntoConstraints = false
        editorCard.fillColorProvider = { OllaTheme.editorBg }
        editorCard.borderColorProvider = { OllaTheme.border }
        editorCard.borderWidthValue = 1
        editorCard.cornerRadiusValue = 12
        themedSurfaces.append(editorCard)

        codeEditorScrollView.translatesAutoresizingMaskIntoConstraints = false
        codeEditorScrollView.hasVerticalScroller = true
        codeEditorScrollView.hasHorizontalScroller = true
        codeEditorScrollView.borderType = .noBorder
        codeEditorScrollView.drawsBackground = false

        codeEditorTextView.isRichText = false
        codeEditorTextView.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        codeEditorTextView.isAutomaticQuoteSubstitutionEnabled = false
        codeEditorTextView.isAutomaticDashSubstitutionEnabled = false
        codeEditorTextView.isAutomaticSpellingCorrectionEnabled = false
        codeEditorTextView.isContinuousSpellCheckingEnabled = false
        codeEditorTextView.textContainerInset = NSSize(width: 12, height: 12)
        codeEditorTextView.autoresizingMask = [.width]
        codeEditorTextView.delegate = self
        codeEditorScrollView.documentView = codeEditorTextView
        editorCard.addSubview(codeEditorScrollView)
        pinEdges(codeEditorScrollView, to: editorCard)

        editorPaneView.addSubview(editorTabsScrollView)
        editorPaneView.addSubview(editorActiveFileLabel)
        editorPaneView.addSubview(editorSaveButton)
        editorPaneView.addSubview(editorCard)

        NSLayoutConstraint.activate([
            editorTabsScrollView.topAnchor.constraint(equalTo: editorPaneView.topAnchor),
            editorTabsScrollView.leadingAnchor.constraint(equalTo: editorPaneView.leadingAnchor),
            editorTabsScrollView.trailingAnchor.constraint(equalTo: editorPaneView.trailingAnchor),
            editorTabsScrollView.heightAnchor.constraint(equalToConstant: 32),

            editorActiveFileLabel.topAnchor.constraint(equalTo: editorTabsScrollView.bottomAnchor, constant: 8),
            editorActiveFileLabel.leadingAnchor.constraint(equalTo: editorPaneView.leadingAnchor),
            editorActiveFileLabel.trailingAnchor.constraint(lessThanOrEqualTo: editorSaveButton.leadingAnchor, constant: -8),

            editorSaveButton.centerYAnchor.constraint(equalTo: editorActiveFileLabel.centerYAnchor),
            editorSaveButton.trailingAnchor.constraint(equalTo: editorPaneView.trailingAnchor),
            editorSaveButton.heightAnchor.constraint(equalToConstant: 26),

            editorCard.topAnchor.constraint(equalTo: editorActiveFileLabel.bottomAnchor, constant: 8),
            editorCard.leadingAnchor.constraint(equalTo: editorPaneView.leadingAnchor),
            editorCard.trailingAnchor.constraint(equalTo: editorPaneView.trailingAnchor),
            editorCard.bottomAnchor.constraint(equalTo: editorPaneView.bottomAnchor)
        ])

        // Terminal Pane
        terminalPaneView.translatesAutoresizingMaskIntoConstraints = false
        terminalPaneView.isHidden = true
        body.addSubview(terminalPaneView)
        pinEdges(terminalPaneView, to: body)

        let termCard = OllaSurfaceView()
        termCard.translatesAutoresizingMaskIntoConstraints = false
        termCard.fillColorProvider = { OllaTheme.terminalBg }
        termCard.borderColorProvider = { OllaTheme.border }
        termCard.borderWidthValue = 1
        termCard.cornerRadiusValue = 12
        themedSurfaces.append(termCard)

        terminalScrollView.translatesAutoresizingMaskIntoConstraints = false
        terminalScrollView.hasVerticalScroller = true
        terminalScrollView.borderType = .noBorder
        terminalScrollView.drawsBackground = false

        terminalOutputView.isEditable = false
        terminalOutputView.isSelectable = true
        terminalOutputView.isRichText = false
        terminalOutputView.font = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
        terminalOutputView.backgroundColor = .clear
        terminalOutputView.textColor = NSColor(calibratedRed: 0.85, green: 0.94, blue: 0.89, alpha: 1.0)
        terminalOutputView.textContainerInset = NSSize(width: 12, height: 12)
        terminalOutputView.autoresizingMask = [.width]
        terminalOutputView.string = "LocalAIOlla Project Terminal ready.\nCommands execute inside your active project folder.\n"
        terminalScrollView.documentView = terminalOutputView
        termCard.addSubview(terminalScrollView)
        pinEdges(terminalScrollView, to: termCard)

        let promptPrefix = NSTextField(labelWithString: "$")
        promptPrefix.translatesAutoresizingMaskIntoConstraints = false
        promptPrefix.font = NSFont.monospacedSystemFont(ofSize: 14, weight: .bold)
        promptPrefix.textColor = OllaTheme.success

        terminalCommandField.translatesAutoresizingMaskIntoConstraints = false
        terminalCommandField.placeholderString = "Run shell command (e.g. ls -la, git status, swift test)..."
        terminalCommandField.font = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
        terminalCommandField.target = self
        terminalCommandField.action = #selector(actionRunTerminalCommand)

        registerPill(terminalRunButton)
        registerPill(terminalClearButton)

        terminalPaneView.addSubview(termCard)
        terminalPaneView.addSubview(promptPrefix)
        terminalPaneView.addSubview(terminalCommandField)
        terminalPaneView.addSubview(terminalRunButton)
        terminalPaneView.addSubview(terminalClearButton)

        NSLayoutConstraint.activate([
            termCard.topAnchor.constraint(equalTo: terminalPaneView.topAnchor),
            termCard.leadingAnchor.constraint(equalTo: terminalPaneView.leadingAnchor),
            termCard.trailingAnchor.constraint(equalTo: terminalPaneView.trailingAnchor),
            termCard.bottomAnchor.constraint(equalTo: terminalCommandField.topAnchor, constant: -10),

            promptPrefix.leadingAnchor.constraint(equalTo: terminalPaneView.leadingAnchor, constant: 4),
            promptPrefix.centerYAnchor.constraint(equalTo: terminalCommandField.centerYAnchor),

            terminalCommandField.leadingAnchor.constraint(equalTo: promptPrefix.trailingAnchor, constant: 8),
            terminalCommandField.trailingAnchor.constraint(equalTo: terminalRunButton.leadingAnchor, constant: -8),
            terminalCommandField.bottomAnchor.constraint(equalTo: terminalPaneView.bottomAnchor),

            terminalRunButton.centerYAnchor.constraint(equalTo: terminalCommandField.centerYAnchor),
            terminalRunButton.trailingAnchor.constraint(equalTo: terminalClearButton.leadingAnchor, constant: -6),
            terminalRunButton.heightAnchor.constraint(equalToConstant: 28),

            terminalClearButton.centerYAnchor.constraint(equalTo: terminalCommandField.centerYAnchor),
            terminalClearButton.trailingAnchor.constraint(equalTo: terminalPaneView.trailingAnchor),
            terminalClearButton.heightAnchor.constraint(equalToConstant: 28)
        ])
    }

    func pinEdges(_ child: NSView, to parent: NSView) {
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: parent.topAnchor),
            child.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            child.bottomAnchor.constraint(equalTo: parent.bottomAnchor)
        ])
    }

    func applyTheme() {
        let appearance = NSAppearance(named: OllaTheme.isDark ? .darkAqua : .aqua)
        NSApp.appearance = appearance
        window?.appearance = appearance

        rootDropSurface.refreshTheme()
        for surface in themedSurfaces { surface.refreshTheme() }
        for btn in pillButtons { btn.updateAppearance() }
        for pill in segmentedPills { pill.updateSelectionUI() }
        for badge in badgeLabels { badge.refreshStyle() }
        for card in starterCards { card.refreshTheme() }

        // Crisp high-contrast text across every label
        brandTitleLabel.textColor = OllaTheme.textPrimary
        brandSubtitleLabel.textColor = OllaTheme.textSecondary
        activeProjectHeaderLabel.textColor = OllaTheme.textSecondary
        projectNameLabel.textColor = OllaTheme.textPrimary
        ollamaStatusLabel.textColor = OllaTheme.textPrimary
        pullStatusLabel.textColor = OllaTheme.textSecondary
        alertBannerLabel.textColor = OllaTheme.textPrimary
        welcomeTitleLabel.textColor = OllaTheme.textPrimary
        welcomeSubtitleLabel.textColor = OllaTheme.textSecondary
        promptPlaceholderLabel.textColor = OllaTheme.textSecondary
        composerDragHintLabel.textColor = OllaTheme.textSecondary
        composerFooterProjectLabel.textColor = OllaTheme.textSecondary
        composerFooterStatusLabel.textColor = OllaTheme.textPrimary
        editorActiveFileLabel.textColor = OllaTheme.textPrimary

        // Crisp high-contrast input fields in both Dark & Light modes
        for field in [workspacePathField, pullModelField, terminalCommandField] {
            field.drawsBackground = true
            field.backgroundColor = OllaTheme.inputBg
            field.textColor = OllaTheme.textPrimary
        }

        // Crisp Auto-Run checkbox title
        autoRunCheckbox.attributedTitle = NSAttributedString(
            string: "Auto-Run Tools",
            attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: OllaTheme.textPrimary
            ]
        )

        // Editor & Composer text views
        codeEditorTextView.backgroundColor = .clear
        codeEditorTextView.textColor = OllaTheme.textPrimary
        codeEditorTextView.insertionPointColor = OllaTheme.accent
        promptTextView.textColor = OllaTheme.textPrimary
        promptTextView.insertionPointColor = OllaTheme.accent

        // Refresh theme toggle icon (☀️ in Dark -> switch to Light, 🌙 in Light -> switch to Dark)
        themeToggleButton.title = OllaTheme.isDark ? "☀︎" : "☾"
        themeToggleButton.updateAppearance()

        // Re-render all lists, tabs, and chat bubbles with new theme colors
        fileOutlineView.reloadData()
        historyTableView.reloadData()
        modelsTableView.reloadData()
        rebuildEditorTabsBar()
        renderActiveTranscript()
    }
}
