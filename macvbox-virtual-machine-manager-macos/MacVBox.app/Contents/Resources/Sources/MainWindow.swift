import AppKit
import Foundation

final class MVBMainWindowController: NSWindowController {
    let manager: MVBVMManager
    var vms: [VMConfig] = []
    var selectedVMID: String?
    var pollTimer: Timer?

    // Root surfaces
    let rootSurface = MVBSurfaceView()
    let sidebarSurface = MVBSurfaceView()
    let toolbarSurface = MVBSurfaceView()
    let heroSurface = MVBSurfaceView()
    let heroIconBadge = MVBSurfaceView()
    let hostFooterSurface = MVBSurfaceView()
    var themedSurfaces: [MVBSurfaceView] = []
    var themedButtons: [MVBPillButton] = []

    // Sidebar controls
    let brandIconView = NSImageView()
    let brandTitleLabel = NSTextField(labelWithString: "MacVBox")
    let brandSubLabel = NSTextField(labelWithString: "VM Manager")
    let themeToggleBtn = MVBPillButton(title: "Light", variant: .secondary)
    let searchField = NSSearchField()
    let sidebarNewBtn = MVBPillButton(title: "+ New Virtual Machine", variant: .primary)
    let vmTableView = NSTableView()
    let vmTableScroll = NSScrollView()
    let hostFooterLabel = NSTextField(wrappingLabelWithString: "")

    // Top toolbar controls
    let tbSettingsBtn = MVBPillButton(title: "Settings", variant: .secondary)
    let tbStartModePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    let tbStartBtn = MVBPillButton(title: "Start", variant: .success)
    let tbPauseBtn = MVBPillButton(title: "Pause", variant: .warning)
    let tbResetBtn = MVBPillButton(title: "Reset", variant: .secondary)
    let tbAcpiBtn = MVBPillButton(title: "ACPI", variant: .secondary)
    let tbForceOffBtn = MVBPillButton(title: "Off", variant: .danger)
    let tbCloneBtn = MVBPillButton(title: "Clone", variant: .secondary)
    let tbMediaBtn = MVBPillButton(title: "Media", variant: .secondary)
    let tbQmpBtn = MVBPillButton(title: "QMP", variant: .secondary)
    let tbDeleteBtn = MVBPillButton(title: "Delete", variant: .danger)

    // Hero header controls
    let heroBannerView = NSImageView()
    let heroOSIconView = NSImageView()
    let heroNameLabel = NSTextField(labelWithString: "No Virtual Machine Selected")
    let heroSubLabel = NSTextField(labelWithString: "Create a new VM or import an appliance to get started.")
    let heroStateBadge = MVBBadgeLabel(text: "Powered Off", colorProvider: { MVBTheme.textSecondary })
    let heroStartBtn = MVBPillButton(title: "Start VM", variant: .primary)
    let heroSettingsBtn = MVBPillButton(title: "Settings", variant: .secondary)
    let heroMountISOBtn = MVBPillButton(title: "Mount ISO", variant: .subtleAccent)
    let heroEjectISOBtn = MVBPillButton(title: "Eject ISO", variant: .ghost)
    let heroVNCBtn = MVBPillButton(title: "Open VNC", variant: .subtleAccent)

    // Pill tabs & pages
    let tabPill = MVBSegmentedPill(items: ["Overview", "Snapshots", "Logs", "Host & Engine", "Guides"], selectedIndex: 0)
    let tabContainer = NSView()
    let detailsPage = NSScrollView()
    let detailsDocView = MVBFlippedView()
    let detailsStack = NSStackView()

    let snapshotsPage = NSView()
    let snapTableView = NSTableView()
    let snapTakeBtn = MVBPillButton(title: "+ Take Snapshot", variant: .primary)
    let snapRestoreBtn = MVBPillButton(title: "Restore Snapshot", variant: .subtleAccent)
    let snapDeleteBtn = MVBPillButton(title: "Delete Snapshot", variant: .danger)
    var currentSnapshots: [SnapshotRecord] = []

    let logsPage = NSView()
    let logsTextView = NSTextView()
    let logsRefreshBtn = MVBPillButton(title: "Refresh Logs", variant: .secondary)
    let logsClearBtn = MVBPillButton(title: "Clear Activity Log", variant: .danger)
    let logsQmpBtn = MVBPillButton(title: "Open QMP Console", variant: .subtleAccent)

    let hostInfoPage = NSScrollView()
    let hostInfoDocView = MVBFlippedView()
    let hostInfoStack = NSStackView()

    let guidesPage = NSScrollView()
    let guidesDocView = MVBFlippedView()
    let guidesStack = NSStackView()

    // Status bar
    let statusBarSurface = MVBSurfaceView()
    let statusLabel = NSTextField(labelWithString: "Ready")

    init(manager: MVBVMManager) {
        self.manager = manager
        MVBTheme.isDark = manager.storage.getSettings().darkMode

        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let w = min(960, max(820, screenFrame.width - 120))
        let h = min(640, max(540, screenFrame.height - 100))
        let rect = NSRect(x: screenFrame.midX - w / 2, y: screenFrame.midY - h / 2, width: w, height: h)

        let window = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = MVBConstants.appDisplayName
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.minSize = NSSize(width: 820, height: 540)
        window.isReleasedWhenClosed = false

        super.init(window: window)
        setupLayout()
        wireActions()
        window.setFrame(rect, display: true)
        applyTheme()
        reloadVMList(selectID: nil)
        startPollingTimer()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupLayout() {
        guard let window = self.window else { return }
        rootSurface.fillColorProvider = { MVBTheme.windowBg }
        window.contentView = rootSurface
        themedSurfaces.append(rootSurface)

        // Left Sidebar (330pt for comfortable, crisp VM cards)
        sidebarSurface.translatesAutoresizingMaskIntoConstraints = false
        sidebarSurface.fillColorProvider = { MVBTheme.sidebarBg }
        sidebarSurface.borderColorProvider = { MVBTheme.border }
        sidebarSurface.borderWidthValue = 1.2
        rootSurface.addSubview(sidebarSurface)
        themedSurfaces.append(sidebarSurface)

        // Right Workspace Container
        let rightContainer = NSView()
        rightContainer.translatesAutoresizingMaskIntoConstraints = false
        rootSurface.addSubview(rightContainer)

        // Bottom Status Bar
        statusBarSurface.translatesAutoresizingMaskIntoConstraints = false
        statusBarSurface.fillColorProvider = { MVBTheme.sidebarBg }
        statusBarSurface.borderColorProvider = { MVBTheme.border }
        statusBarSurface.borderWidthValue = 1.2
        rootSurface.addSubview(statusBarSurface)
        themedSurfaces.append(statusBarSurface)

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        statusBarSurface.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            sidebarSurface.topAnchor.constraint(equalTo: rootSurface.topAnchor),
            sidebarSurface.leadingAnchor.constraint(equalTo: rootSurface.leadingAnchor),
            sidebarSurface.bottomAnchor.constraint(equalTo: statusBarSurface.topAnchor),
            sidebarSurface.widthAnchor.constraint(equalToConstant: 236),

            rightContainer.topAnchor.constraint(equalTo: rootSurface.topAnchor),
            rightContainer.leadingAnchor.constraint(equalTo: sidebarSurface.trailingAnchor),
            rightContainer.trailingAnchor.constraint(equalTo: rootSurface.trailingAnchor),
            rightContainer.bottomAnchor.constraint(equalTo: statusBarSurface.topAnchor),

            statusBarSurface.leadingAnchor.constraint(equalTo: rootSurface.leadingAnchor),
            statusBarSurface.trailingAnchor.constraint(equalTo: rootSurface.trailingAnchor),
            statusBarSurface.bottomAnchor.constraint(equalTo: rootSurface.bottomAnchor),
            statusBarSurface.heightAnchor.constraint(equalToConstant: 30),

            statusLabel.leadingAnchor.constraint(equalTo: statusBarSurface.leadingAnchor, constant: 18),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: statusBarSurface.trailingAnchor, constant: -18),
            statusLabel.centerYAnchor.constraint(equalTo: statusBarSurface.centerYAnchor)
        ])

        buildSidebar()
        buildRightWorkspace(in: rightContainer)
    }

    private func buildSidebar() {
        brandIconView.translatesAutoresizingMaskIntoConstraints = false
        brandIconView.imageScaling = .scaleProportionallyUpOrDown
        brandIconView.image = MVBImageIO.loadAppIcon(maxPixelSize: 64)

        brandTitleLabel.font = NSFont.systemFont(ofSize: 18, weight: .bold)
        brandSubLabel.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)

        let titleCol = NSStackView(views: [brandTitleLabel, brandSubLabel])
        titleCol.orientation = .vertical
        titleCol.alignment = .leading
        titleCol.spacing = 1

        themeToggleBtn.translatesAutoresizingMaskIntoConstraints = false
        themedButtons.append(themeToggleBtn)

        let brandRow = NSStackView(views: [brandIconView, titleCol, NSView(), themeToggleBtn])
        brandRow.orientation = .horizontal
        brandRow.alignment = .centerY
        brandRow.spacing = 10
        brandRow.translatesAutoresizingMaskIntoConstraints = false
        sidebarSurface.addSubview(brandRow)

        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.placeholderString = "Filter virtual machines..."
        searchField.font = NSFont.systemFont(ofSize: 13)
        sidebarSurface.addSubview(searchField)

        sidebarNewBtn.translatesAutoresizingMaskIntoConstraints = false
        themedButtons.append(sidebarNewBtn)
        sidebarSurface.addSubview(sidebarNewBtn)

        // VM Table (custom rounded card rows, zero harsh system highlight)
        vmTableScroll.translatesAutoresizingMaskIntoConstraints = false
        vmTableScroll.hasVerticalScroller = true
        vmTableScroll.drawsBackground = false
        vmTableScroll.borderType = .noBorder
        sidebarSurface.addSubview(vmTableScroll)

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("vm"))
        col.width = 208
        vmTableView.addTableColumn(col)
        vmTableView.headerView = nil
        vmTableView.rowHeight = 66
        vmTableView.backgroundColor = .clear
        vmTableView.selectionHighlightStyle = .none
        vmTableView.intercellSpacing = NSSize(width: 0, height: 6)
        vmTableScroll.documentView = vmTableView

        // Host Footer Card
        hostFooterSurface.translatesAutoresizingMaskIntoConstraints = false
        hostFooterSurface.fillColorProvider = { MVBTheme.cardBg }
        hostFooterSurface.borderColorProvider = { MVBTheme.borderStrong }
        hostFooterSurface.borderWidthValue = 1.2
        hostFooterSurface.cornerRadiusValue = 12
        sidebarSurface.addSubview(hostFooterSurface)
        themedSurfaces.append(hostFooterSurface)

        hostFooterLabel.translatesAutoresizingMaskIntoConstraints = false
        hostFooterLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        hostFooterLabel.lineBreakMode = .byWordWrapping
        hostFooterLabel.maximumNumberOfLines = 0
        hostFooterLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        hostFooterSurface.addSubview(hostFooterLabel)

        NSLayoutConstraint.activate([
            brandIconView.widthAnchor.constraint(equalToConstant: 36),
            brandIconView.heightAnchor.constraint(equalToConstant: 36),

            brandRow.topAnchor.constraint(equalTo: sidebarSurface.topAnchor, constant: 40),
            brandRow.leadingAnchor.constraint(equalTo: sidebarSurface.leadingAnchor, constant: 18),
            brandRow.trailingAnchor.constraint(equalTo: sidebarSurface.trailingAnchor, constant: -18),

            searchField.topAnchor.constraint(equalTo: brandRow.bottomAnchor, constant: 16),
            searchField.leadingAnchor.constraint(equalTo: sidebarSurface.leadingAnchor, constant: 16),
            searchField.trailingAnchor.constraint(equalTo: sidebarSurface.trailingAnchor, constant: -16),

            sidebarNewBtn.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 12),
            sidebarNewBtn.leadingAnchor.constraint(equalTo: sidebarSurface.leadingAnchor, constant: 16),
            sidebarNewBtn.trailingAnchor.constraint(equalTo: sidebarSurface.trailingAnchor, constant: -16),
            sidebarNewBtn.heightAnchor.constraint(equalToConstant: 38),

            vmTableScroll.topAnchor.constraint(equalTo: sidebarNewBtn.bottomAnchor, constant: 14),
            vmTableScroll.leadingAnchor.constraint(equalTo: sidebarSurface.leadingAnchor, constant: 14),
            vmTableScroll.trailingAnchor.constraint(equalTo: sidebarSurface.trailingAnchor, constant: -14),
            vmTableScroll.bottomAnchor.constraint(equalTo: hostFooterSurface.topAnchor, constant: -14),

            hostFooterSurface.leadingAnchor.constraint(equalTo: sidebarSurface.leadingAnchor, constant: 16),
            hostFooterSurface.trailingAnchor.constraint(equalTo: sidebarSurface.trailingAnchor, constant: -16),
            hostFooterSurface.bottomAnchor.constraint(equalTo: sidebarSurface.bottomAnchor, constant: -16),

            hostFooterLabel.topAnchor.constraint(equalTo: hostFooterSurface.topAnchor, constant: 12),
            hostFooterLabel.bottomAnchor.constraint(equalTo: hostFooterSurface.bottomAnchor, constant: -12),
            hostFooterLabel.leadingAnchor.constraint(equalTo: hostFooterSurface.leadingAnchor, constant: 14),
            hostFooterLabel.trailingAnchor.constraint(equalTo: hostFooterSurface.trailingAnchor, constant: -14)
        ])
    }

    private func buildRightWorkspace(in container: NSView) {
        // Top Action Toolbar (spacious 56pt height)
        toolbarSurface.translatesAutoresizingMaskIntoConstraints = false
        toolbarSurface.fillColorProvider = { MVBTheme.cardBg }
        toolbarSurface.borderColorProvider = { MVBTheme.border }
        toolbarSurface.borderWidthValue = 1.2
        container.addSubview(toolbarSurface)
        themedSurfaces.append(toolbarSurface)

        tbStartModePopup.addItems(withTitles: ["Normal", "Headless", "Detachable"])
        tbStartModePopup.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        tbStartModePopup.translatesAutoresizingMaskIntoConstraints = false

        let tbButtons = [tbSettingsBtn, tbStartBtn, tbPauseBtn, tbResetBtn, tbAcpiBtn, tbForceOffBtn, tbCloneBtn, tbMediaBtn, tbQmpBtn, tbDeleteBtn]
        themedButtons.append(contentsOf: tbButtons)

        let tbStack = NSStackView(views: [
            tbStartModePopup, tbStartBtn, tbPauseBtn, tbResetBtn, tbAcpiBtn, tbForceOffBtn,
            NSView(),
            tbSettingsBtn, tbCloneBtn, tbMediaBtn, tbQmpBtn, tbDeleteBtn
        ])
        tbStack.orientation = .horizontal
        tbStack.alignment = .centerY
        tbStack.spacing = 5
        tbStack.translatesAutoresizingMaskIntoConstraints = false
        toolbarSurface.addSubview(tbStack)

        // Hero Header Card
        heroSurface.translatesAutoresizingMaskIntoConstraints = false
        heroSurface.fillColorProvider = { MVBTheme.cardBg }
        heroSurface.borderColorProvider = { MVBTheme.borderStrong }
        heroSurface.borderWidthValue = 1.2
        heroSurface.cornerRadiusValue = 16
        heroSurface.layer?.masksToBounds = true
        container.addSubview(heroSurface)
        themedSurfaces.append(heroSurface)

        heroBannerView.translatesAutoresizingMaskIntoConstraints = false
        heroBannerView.imageScaling = .scaleAxesIndependently
        heroBannerView.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        heroBannerView.setContentCompressionResistancePriority(.init(1), for: .vertical)
        heroBannerView.setContentHuggingPriority(.init(1), for: .horizontal)
        heroBannerView.setContentHuggingPriority(.init(1), for: .vertical)
        heroSurface.addSubview(heroBannerView)
        NSLayoutConstraint.activate([
            heroSurface.heightAnchor.constraint(equalToConstant: 124),
            heroBannerView.topAnchor.constraint(equalTo: heroSurface.topAnchor),
            heroBannerView.bottomAnchor.constraint(equalTo: heroSurface.bottomAnchor),
            heroBannerView.leadingAnchor.constraint(equalTo: heroSurface.leadingAnchor),
            heroBannerView.trailingAnchor.constraint(equalTo: heroSurface.trailingAnchor)
        ])

        heroIconBadge.translatesAutoresizingMaskIntoConstraints = false
        heroIconBadge.fillColorProvider = { MVBTheme.elevatedBg }
        heroIconBadge.borderColorProvider = { MVBTheme.border }
        heroIconBadge.borderWidthValue = 1
        heroIconBadge.cornerRadiusValue = 14
        themedSurfaces.append(heroIconBadge)

        heroOSIconView.translatesAutoresizingMaskIntoConstraints = false
        heroOSIconView.imageScaling = .scaleProportionallyUpOrDown
        heroIconBadge.addSubview(heroOSIconView)
        NSLayoutConstraint.activate([
            heroIconBadge.widthAnchor.constraint(equalToConstant: 46),
            heroIconBadge.heightAnchor.constraint(equalToConstant: 46),
            heroOSIconView.centerXAnchor.constraint(equalTo: heroIconBadge.centerXAnchor),
            heroOSIconView.centerYAnchor.constraint(equalTo: heroIconBadge.centerYAnchor),
            heroOSIconView.widthAnchor.constraint(equalToConstant: 32),
            heroOSIconView.heightAnchor.constraint(equalToConstant: 32)
        ])

        heroNameLabel.font = NSFont.systemFont(ofSize: 18, weight: .bold)
        heroNameLabel.lineBreakMode = .byTruncatingTail
        heroNameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        heroSubLabel.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        heroSubLabel.lineBreakMode = .byTruncatingTail
        heroSubLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let heroTextCol = NSStackView(views: [heroNameLabel, heroSubLabel])
        heroTextCol.orientation = .vertical
        heroTextCol.alignment = .leading
        heroTextCol.spacing = 3

        let heroQuickBtns = [heroStartBtn, heroVNCBtn, heroSettingsBtn, heroMountISOBtn, heroEjectISOBtn]
        themedButtons.append(contentsOf: heroQuickBtns)

        let heroTopRow = NSStackView(views: [heroIconBadge, heroTextCol, NSView(), heroStateBadge])
        heroTopRow.orientation = .horizontal
        heroTopRow.alignment = .centerY
        heroTopRow.spacing = 12

        let heroActionRow = NSStackView(views: [heroStartBtn, heroVNCBtn, heroSettingsBtn, heroMountISOBtn, heroEjectISOBtn, NSView()])
        heroActionRow.orientation = .horizontal
        heroActionRow.alignment = .centerY
        heroActionRow.spacing = 8

        let heroRow = NSStackView(views: [heroTopRow, heroActionRow])
        heroRow.orientation = .vertical
        heroRow.alignment = .leading
        heroRow.spacing = 10
        heroRow.translatesAutoresizingMaskIntoConstraints = false
        heroSurface.addSubview(heroRow)
        heroTopRow.widthAnchor.constraint(equalTo: heroRow.widthAnchor).isActive = true

        // Pill Tab Switcher
        tabPill.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(tabPill)

        // Tab Page Container
        tabContainer.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(tabContainer)

        NSLayoutConstraint.activate([
            toolbarSurface.topAnchor.constraint(equalTo: container.topAnchor, constant: 28),
            toolbarSurface.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            toolbarSurface.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            toolbarSurface.heightAnchor.constraint(equalToConstant: 46),

            tbStack.leadingAnchor.constraint(equalTo: toolbarSurface.leadingAnchor, constant: 20),
            tbStack.trailingAnchor.constraint(equalTo: toolbarSurface.trailingAnchor, constant: -20),
            tbStack.centerYAnchor.constraint(equalTo: toolbarSurface.centerYAnchor),

            heroSurface.topAnchor.constraint(equalTo: toolbarSurface.bottomAnchor, constant: 12),
            heroSurface.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 22),
            heroSurface.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -22),

            heroRow.topAnchor.constraint(equalTo: heroSurface.topAnchor, constant: 14),
            heroRow.bottomAnchor.constraint(equalTo: heroSurface.bottomAnchor, constant: -14),
            heroRow.leadingAnchor.constraint(equalTo: heroSurface.leadingAnchor, constant: 20),
            heroRow.trailingAnchor.constraint(equalTo: heroSurface.trailingAnchor, constant: -20),

            tabPill.topAnchor.constraint(equalTo: heroSurface.bottomAnchor, constant: 12),
            tabPill.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 22),

            tabContainer.topAnchor.constraint(equalTo: tabPill.bottomAnchor, constant: 12),
            tabContainer.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 22),
            tabContainer.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -22),
            tabContainer.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -18)
        ])

        buildTabPages()
    }

    private func buildTabPages() {
        // 1. Details Page (Scrollable 2-Column Bento Grid)
        detailsPage.translatesAutoresizingMaskIntoConstraints = false
        detailsPage.hasVerticalScroller = true
        detailsPage.drawsBackground = false
        detailsPage.borderType = .noBorder
        detailsDocView.translatesAutoresizingMaskIntoConstraints = false
        detailsStack.orientation = .vertical
        detailsStack.alignment = .leading
        detailsStack.spacing = 16
        detailsStack.translatesAutoresizingMaskIntoConstraints = false
        detailsDocView.addSubview(detailsStack)
        detailsPage.documentView = detailsDocView

        // 2. Snapshots Page
        snapshotsPage.translatesAutoresizingMaskIntoConstraints = false
        themedButtons.append(contentsOf: [snapTakeBtn, snapRestoreBtn, snapDeleteBtn])
        let snapBar = NSStackView(views: [snapTakeBtn, snapRestoreBtn, snapDeleteBtn, NSView()])
        snapBar.orientation = .horizontal
        snapBar.spacing = 10
        snapBar.translatesAutoresizingMaskIntoConstraints = false
        snapshotsPage.addSubview(snapBar)

        let snapScroll = NSScrollView()
        snapScroll.hasVerticalScroller = true
        snapScroll.borderType = .bezelBorder
        snapScroll.translatesAutoresizingMaskIntoConstraints = false
        for (id, title, w) in [
            ("name", "Snapshot Name", CGFloat(220)),
            ("desc", "Description", CGFloat(340)),
            ("disk", "Disk File", CGFloat(260)),
            ("created", "Created", CGFloat(200))
        ] {
            let c = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            c.title = title
            c.width = w
            snapTableView.addTableColumn(c)
        }
        snapTableView.rowHeight = 32
        snapScroll.documentView = snapTableView
        snapshotsPage.addSubview(snapScroll)

        NSLayoutConstraint.activate([
            snapBar.topAnchor.constraint(equalTo: snapshotsPage.topAnchor),
            snapBar.leadingAnchor.constraint(equalTo: snapshotsPage.leadingAnchor),
            snapBar.trailingAnchor.constraint(equalTo: snapshotsPage.trailingAnchor),

            snapScroll.topAnchor.constraint(equalTo: snapBar.bottomAnchor, constant: 14),
            snapScroll.leadingAnchor.constraint(equalTo: snapshotsPage.leadingAnchor),
            snapScroll.trailingAnchor.constraint(equalTo: snapshotsPage.trailingAnchor),
            snapScroll.bottomAnchor.constraint(equalTo: snapshotsPage.bottomAnchor)
        ])

        // 3. Logs & Console Page
        logsPage.translatesAutoresizingMaskIntoConstraints = false
        themedButtons.append(contentsOf: [logsRefreshBtn, logsClearBtn, logsQmpBtn])
        let logsBar = NSStackView(views: [logsRefreshBtn, logsClearBtn, logsQmpBtn, NSView()])
        logsBar.orientation = .horizontal
        logsBar.spacing = 10
        logsBar.translatesAutoresizingMaskIntoConstraints = false
        logsPage.addSubview(logsBar)

        let logsScroll = NSScrollView()
        logsScroll.hasVerticalScroller = true
        logsScroll.borderType = .bezelBorder
        logsScroll.translatesAutoresizingMaskIntoConstraints = false
        logsTextView.isEditable = false
        logsTextView.font = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
        logsTextView.textContainerInset = NSSize(width: 12, height: 12)
        logsScroll.documentView = logsTextView
        logsPage.addSubview(logsScroll)

        NSLayoutConstraint.activate([
            logsBar.topAnchor.constraint(equalTo: logsPage.topAnchor),
            logsBar.leadingAnchor.constraint(equalTo: logsPage.leadingAnchor),
            logsBar.trailingAnchor.constraint(equalTo: logsPage.trailingAnchor),

            logsScroll.topAnchor.constraint(equalTo: logsBar.bottomAnchor, constant: 14),
            logsScroll.leadingAnchor.constraint(equalTo: logsPage.leadingAnchor),
            logsScroll.trailingAnchor.constraint(equalTo: logsPage.trailingAnchor),
            logsScroll.bottomAnchor.constraint(equalTo: logsPage.bottomAnchor)
        ])

        // 4. Host Info Page
        hostInfoPage.translatesAutoresizingMaskIntoConstraints = false
        hostInfoPage.hasVerticalScroller = true
        hostInfoPage.drawsBackground = false
        hostInfoPage.borderType = .noBorder
        hostInfoDocView.translatesAutoresizingMaskIntoConstraints = false
        hostInfoStack.orientation = .vertical
        hostInfoStack.alignment = .leading
        hostInfoStack.spacing = 16
        hostInfoStack.translatesAutoresizingMaskIntoConstraints = false
        hostInfoDocView.addSubview(hostInfoStack)
        hostInfoPage.documentView = hostInfoDocView

        // 5. Quick Guides Page
        guidesPage.translatesAutoresizingMaskIntoConstraints = false
        guidesPage.hasVerticalScroller = true
        guidesPage.drawsBackground = false
        guidesPage.borderType = .noBorder
        guidesDocView.translatesAutoresizingMaskIntoConstraints = false
        guidesStack.orientation = .vertical
        guidesStack.alignment = .leading
        guidesStack.spacing = 16
        guidesStack.translatesAutoresizingMaskIntoConstraints = false
        guidesDocView.addSubview(guidesStack)
        guidesPage.documentView = guidesDocView

        for page in [detailsPage, snapshotsPage, logsPage, hostInfoPage, guidesPage] {
            tabContainer.addSubview(page)
            NSLayoutConstraint.activate([
                page.topAnchor.constraint(equalTo: tabContainer.topAnchor),
                page.leadingAnchor.constraint(equalTo: tabContainer.leadingAnchor),
                page.trailingAnchor.constraint(equalTo: tabContainer.trailingAnchor),
                page.bottomAnchor.constraint(equalTo: tabContainer.bottomAnchor)
            ])
        }

        NSLayoutConstraint.activate([
            detailsDocView.topAnchor.constraint(equalTo: detailsPage.contentView.topAnchor),
            detailsDocView.leadingAnchor.constraint(equalTo: detailsPage.contentView.leadingAnchor),
            detailsDocView.widthAnchor.constraint(equalTo: detailsPage.contentView.widthAnchor),

            detailsStack.topAnchor.constraint(equalTo: detailsDocView.topAnchor),
            detailsStack.leadingAnchor.constraint(equalTo: detailsDocView.leadingAnchor),
            detailsStack.trailingAnchor.constraint(equalTo: detailsDocView.trailingAnchor),
            detailsStack.bottomAnchor.constraint(equalTo: detailsDocView.bottomAnchor, constant: -20),

            hostInfoDocView.topAnchor.constraint(equalTo: hostInfoPage.contentView.topAnchor),
            hostInfoDocView.leadingAnchor.constraint(equalTo: hostInfoPage.contentView.leadingAnchor),
            hostInfoDocView.widthAnchor.constraint(equalTo: hostInfoPage.contentView.widthAnchor),

            hostInfoStack.topAnchor.constraint(equalTo: hostInfoDocView.topAnchor),
            hostInfoStack.leadingAnchor.constraint(equalTo: hostInfoDocView.leadingAnchor),
            hostInfoStack.trailingAnchor.constraint(equalTo: hostInfoDocView.trailingAnchor),
            hostInfoStack.bottomAnchor.constraint(equalTo: hostInfoDocView.bottomAnchor, constant: -20),

            guidesDocView.topAnchor.constraint(equalTo: guidesPage.contentView.topAnchor),
            guidesDocView.leadingAnchor.constraint(equalTo: guidesPage.contentView.leadingAnchor),
            guidesDocView.widthAnchor.constraint(equalTo: guidesPage.contentView.widthAnchor),

            guidesStack.topAnchor.constraint(equalTo: guidesDocView.topAnchor),
            guidesStack.leadingAnchor.constraint(equalTo: guidesDocView.leadingAnchor),
            guidesStack.trailingAnchor.constraint(equalTo: guidesDocView.trailingAnchor),
            guidesStack.bottomAnchor.constraint(equalTo: guidesDocView.bottomAnchor, constant: -20)
        ])

        switchTab(to: 0)
    }

    func switchTab(to index: Int) {
        detailsPage.isHidden = (index != 0)
        snapshotsPage.isHidden = (index != 1)
        logsPage.isHidden = (index != 2)
        hostInfoPage.isHidden = (index != 3)
        guidesPage.isHidden = (index != 4)
        if index == 1 { reloadSnapshots() }
        if index == 2 { reloadLogs() }
        if index == 3 { rebuildHostInfoCards() }
        if index == 4 { rebuildGuidesCards() }
    }

    // MARK: - High-Contrast Bento Card Builder

    func makeBentoCard(
        title: String,
        rows: [(String, String)],
        monospaceValue: Bool = false,
        trailingAction: (String, Selector)? = nil
    ) -> MVBSurfaceView {
        let card = MVBSurfaceView()
        card.translatesAutoresizingMaskIntoConstraints = false
        card.fillColorProvider = { monospaceValue ? MVBTheme.codeBg : MVBTheme.cardBg }
        card.borderColorProvider = { MVBTheme.borderStrong }
        card.borderWidthValue = 1.2
        card.cornerRadiusValue = 14
        card.refreshTheme()

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        let head = NSStackView()
        head.orientation = .horizontal
        head.alignment = .centerY
        let titleLbl = NSTextField(labelWithString: title)
        titleLbl.font = NSFont.systemFont(ofSize: 14.5, weight: .bold)
        titleLbl.textColor = MVBTheme.accent
        head.addArrangedSubview(titleLbl)
        head.addArrangedSubview(NSView())
        if let (btnTitle, sel) = trailingAction {
            let b = MVBPillButton(title: btnTitle, variant: .subtleAccent, target: self, action: sel)
            head.addArrangedSubview(b)
        }
        stack.addArrangedSubview(head)
        head.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        for (k, v) in rows {
            let row = NSStackView()
            row.orientation = .horizontal
            row.alignment = .top
            row.spacing = 12
            let kLbl = NSTextField(labelWithString: k)
            kLbl.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
            kLbl.textColor = MVBTheme.textSecondary
            kLbl.widthAnchor.constraint(equalToConstant: 118).isActive = true

            let vLbl = NSTextField(wrappingLabelWithString: v)
            vLbl.font = monospaceValue
                ? NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
                : NSFont.systemFont(ofSize: 12.5, weight: .medium)
            vLbl.textColor = MVBTheme.textPrimary
            vLbl.isSelectable = true
            vLbl.lineBreakMode = .byCharWrapping
            vLbl.maximumNumberOfLines = 0
            vLbl.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            vLbl.setContentHuggingPriority(.defaultLow, for: .horizontal)

            row.addArrangedSubview(kLbl)
            row.addArrangedSubview(vLbl)
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18)
        ])
        return card
    }

    func makeBentoPair(_ left: NSView, _ right: NSView) -> NSStackView {
        let pair = NSStackView(views: [left, right])
        pair.orientation = .horizontal
        pair.alignment = .top
        pair.distribution = .fillEqually
        pair.spacing = 16
        pair.translatesAutoresizingMaskIntoConstraints = false
        return pair
    }

    // MARK: - High-Contrast Theme Refresh

    func applyTheme() {
        let appearance = NSAppearance(named: MVBTheme.isDark ? .darkAqua : .aqua)
        window?.appearance = appearance
        window?.backgroundColor = MVBTheme.windowBg
        searchField.appearance = appearance
        tbStartModePopup.appearance = appearance
        snapTableView.appearance = appearance

        for s in themedSurfaces { s.refreshTheme() }
        for b in themedButtons { b.updateAppearance() }
        tabPill.updateSelectionUI()
        heroStateBadge.refreshStyle()

        brandTitleLabel.textColor = MVBTheme.textPrimary
        brandSubLabel.textColor = MVBTheme.textSecondary
        hostFooterLabel.textColor = MVBTheme.textPrimary
        heroNameLabel.textColor = MVBTheme.textPrimary
        heroSubLabel.textColor = MVBTheme.textSecondary
        statusLabel.textColor = MVBTheme.textSecondary
        themeToggleBtn.title = MVBTheme.isDark ? "Light" : "Dark"
        themeToggleBtn.updateAppearance()

        logsTextView.backgroundColor = MVBTheme.codeBg
        logsTextView.textColor = MVBTheme.textPrimary

        vmTableView.reloadData()
        snapTableView.reloadData()
        heroBannerView.image = MVBImageIO.loadBanner(isDark: MVBTheme.isDark)
        heroBannerView.alphaValue = MVBTheme.isDark ? 0.55 : 0.72
        rebuildDetailsCards()
        rebuildHostInfoCards()
        rebuildGuidesCards()
        refreshHostFooter()
    }
}
