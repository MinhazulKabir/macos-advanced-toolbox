import AppKit
import Foundation
import UniformTypeIdentifiers

final class IMTMainWindowController: NSWindowController {
    // State
    var theme: IMTTheme = IMTTheme(isDark: IMTStorage.shared.state.darkMode)
    var connectedDevices: [ConnectedDevice] = []
    var displayedDevices: [ConnectedDevice] = []
    var selectedDevice: ConnectedDevice?
    var currentSummary: DeviceSummary?
    var currentReport: VerificationReport?
    var installedApps: [AppRecord] = []
    var filteredApps: [AppRecord] = []
    var currentFilesURL: URL = IMTConstants.exportsDir
    var fileEntries: [AFCEntry] = []
    var mediaEntries: [AFCEntry] = []
    var selectedMediaCategory: String = "All"
    var backupRecords: [BackupRecord] = []
    var isSyslogRunning = false
    var usbPollTimer: Timer?
    var isScanningDevices = false
    var lastLiveUDIDs: Set<String> = []
    var activeNavIndex: Int = 0
    var syslogBuffer: String = "[iMacTools] Click 'Start Stream' to monitor live macOS usbmuxd & Apple MobileDevice USB logs.\n"

    // Root Containers & Crisp Zone Dividers
    let rootView = NSView()
    let sidebarEffectView = NSVisualEffectView()
    let sidebarDivider = IMTSurfaceView()
    let mainAreaView = NSView()
    let topBarView = IMTSurfaceView()
    let topBarDivider = IMTSurfaceView()
    let statusBarView = IMTSurfaceView()
    let statusBarDivider = IMTSurfaceView()

    // Sidebar Controls
    let brandIconView = NSImageView()
    let brandTitleLabel = NSTextField(labelWithString: IMTConstants.appName)
    let brandSubLabel = NSTextField(labelWithString: "v3.4 Pro Suite")
    let themeButton = IMTPillButton(title: "Light", style: .secondary, target: nil, action: nil)
    let devicePopup = NSPopUpButton()
    let refreshSidebarButton = IMTPillButton(title: "Scan USB", style: .primary, target: nil, action: nil)
    var navRows: [IMTNavRowButton] = []
    let navItems: [(String, String)] = [
        ("iDevice Overview", "iphone.gen3"),
        ("Verify & Battery", "battery.100percent.bolt"),
        ("Apps Manager", "square.grid.2x2"),
        ("Media & Photos", "photo.on.rectangle.angled"),
        ("Files & Data", "folder"),
        ("Smart Flash & IPSW", "bolt.circle"),
        ("Backup & Restore", "externaldrive.badge.timemachine"),
        ("Toolbox (12 Tools)", "wrench.and.screwdriver"),
        ("Realtime Log", "terminal")
    ]
    let sidebarFooterCard = IMTSurfaceView()
    let sidebarFooterDot = IMTSurfaceView()
    let sidebarFooterLabel = NSTextField(labelWithString: "USB & BMS Engine Ready")

    // Top Bar & Hero Card
    let topDeviceTitleLabel = NSTextField(labelWithString: "No iPhone or iPad Connected")
    let topStatusBadge = IMTBadgeLabel(text: "Waiting for USB")
    let topRefreshButton = IMTPillButton(title: "Refresh", style: .secondary, target: nil, action: nil)
    let topVerifyButton = IMTPillButton(title: "Verify", style: .success, target: nil, action: nil)
    let topBackupButton = IMTPillButton(title: "Backup", style: .primary, target: nil, action: nil)

    let heroSurface = IMTSurfaceView()
    let heroBannerView = NSImageView()
    let heroScrimView = IMTSurfaceView()
    let heroIconCard = IMTSurfaceView()
    let heroIconView = NSImageView()
    let heroTitleLabel = NSTextField(labelWithString: "Connect Your iPhone or iPad via USB")
    let heroSubLabel = NSTextField(wrappingLabelWithString: "Plug in your device and tap 'Trust This Computer'. Reads real BMS Battery Health even on non-Apple batteries.")
    let heroBadge1 = IMTBadgeLabel(text: "macOS Native")
    let heroBadge2 = IMTBadgeLabel(text: "Raw BMS Ready")

    let tabContainer = NSView()
    var tabViews: [NSView] = []

    // Dynamic themed collections
    var surfaceCards: [IMTSurfaceView] = []
    var kpiAccentStrips: [(IMTSurfaceView, NSImageView, String)] = []
    var tableScrollViews: [NSScrollView] = []
    var sectionHeaders: [NSTextField] = []
    var secondaryLabels: [NSTextField] = []
    var allPillButtons: [IMTPillButton] = []

    // Tab 0: Overview
    var overviewSpecLabels: [String: NSTextField] = [:]
    let storageBar = IMTProgressBar()
    let storageStatLabel = NSTextField(wrappingLabelWithString: "Storage details appear when an iDevice is connected.")
    let batteryBar = IMTProgressBar()
    let batteryStatLabel = NSTextField(wrappingLabelWithString: "Original Battery Health & Cycle Count appear when USB-Trusted or via Analytics (.ips).")

    // Tab 1: Verify & Original Battery KPI Strip
    let verifyScoreCard = IMTSurfaceView()
    let verifyScoreLabel = NSTextField(labelWithString: "— / 100")
    let verifyVerdictLabel = NSTextField(labelWithString: "Run Verification or Import Analytics (.ips) for Original Battery Health")
    let verifyRunBtn = IMTPillButton(title: "Verify", style: .primary, target: nil, action: nil)
    let verifyIPSBtn = IMTPillButton(title: "Import .ips", style: .warning, target: nil, action: nil)
    let verifyHTMLBtn = IMTPillButton(title: "HTML", style: .success, target: nil, action: nil)
    let verifyTXTBtn = IMTPillButton(title: "TXT", style: .secondary, target: nil, action: nil)
    let kpiHealthVal = NSTextField(labelWithString: "—")
    let kpiCycleVal = NSTextField(labelWithString: "—")
    let kpiCapVal = NSTextField(labelWithString: "—")
    let kpiTempVal = NSTextField(labelWithString: "—")
    let verifyTableView = NSTableView()

    // Tab 2: Apps
    let appSearchField = NSSearchField()
    let appsRefreshBtn = IMTPillButton(title: "Load Apps", style: .secondary, target: nil, action: nil)
    let appsInstallBtn = IMTPillButton(title: "Install .ipa", style: .primary, target: nil, action: nil)
    let appsLaunchBtn = IMTPillButton(title: "Launch", style: .success, target: nil, action: nil)
    let appsUninstallBtn = IMTPillButton(title: "Uninstall", style: .danger, target: nil, action: nil)
    let appsTableView = NSTableView()

    // Tab 3: Media & Photos
    let mediaCatPill = IMTSegmentedPill(items: ["All", "Photos", "Videos", "Music", "Ringtones", "Books"])
    let mediaImportDCIMBtn = IMTPillButton(title: "Import from iPhone", style: .primary, target: nil, action: nil)
    let mediaHeicBtn = IMTPillButton(title: "HEIC→JPG", style: .success, target: nil, action: nil)
    let mediaRingtoneBtn = IMTPillButton(title: "Make .m4r", style: .secondary, target: nil, action: nil)
    let mediaTableView = NSTableView()

    // Tab 4: Files & Data
    let filesPathLabel = NSTextField(labelWithString: "~/iMacTools Exports")
    let filesUpBtn = IMTPillButton(title: "Up", style: .secondary, target: nil, action: nil)
    let filesImportBtn = IMTPillButton(title: "Import", style: .primary, target: nil, action: nil)
    let filesNewFolderBtn = IMTPillButton(title: "New Folder", style: .secondary, target: nil, action: nil)
    let filesRevealBtn = IMTPillButton(title: "Finder", style: .secondary, target: nil, action: nil)
    let filesDeleteBtn = IMTPillButton(title: "Delete", style: .danger, target: nil, action: nil)
    let filesTableView = NSTableView()

    // Tab 5: Smart Flash & IPSW
    let ipswResultLabel = NSTextField(wrappingLabelWithString: "Select a downloaded .ipsw firmware file to inspect its iOS version, Build number, supported models, and SHA-256 checksum.")
    let flashModeLabel = NSTextField(wrappingLabelWithString: "Device Mode: Normal / Waiting for USB. Connect in Recovery (0x1281) or DFU (0x1227) mode for automatic detection.")

    // Tab 6: Backup & Restore
    let backupCreateBtn = IMTPillButton(title: "Create Snapshot", style: .primary, target: nil, action: nil)
    let backupScanFinderBtn = IMTPillButton(title: "Scan Finder Backups", style: .success, target: nil, action: nil)
    let backupOpenDirBtn = IMTPillButton(title: "Open Folder", style: .secondary, target: nil, action: nil)
    let backupDeleteBtn = IMTPillButton(title: "Delete", style: .danger, target: nil, action: nil)
    let backupTableView = NSTableView()

    // Tab 8: Syslog
    let syslogFilterField = NSSearchField()
    let syslogStartBtn = IMTPillButton(title: "Start Stream", style: .primary, target: nil, action: nil)
    let syslogStopBtn = IMTPillButton(title: "Stop", style: .warning, target: nil, action: nil)
    let syslogClearBtn = IMTPillButton(title: "Clear", style: .secondary, target: nil, action: nil)
    let syslogExportBtn = IMTPillButton(title: "Export .txt", style: .success, target: nil, action: nil)
    let syslogTextView = NSTextView()
    let syslogScrollView = NSScrollView()

    // Status Bar
    let statusDot = IMTSurfaceView()
    let statusLabel = NSTextField(labelWithString: "Ready — Connect an iPhone or iPad via USB")

    init() {
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 640),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = "\(IMTConstants.appName) \(IMTConstants.appVersion)"
        win.titlebarAppearsTransparent = true
        win.minSize = NSSize(width: 820, height: 540)
        win.center()
        win.isReleasedWhenClosed = false
        super.init(window: win)

        buildLayout()
        applyTheme()
    }

    func startServices() {
        refreshDevices(silent: true)
        startUSBAutoMonitor()
        refreshFilesList()
        reloadBackupsList()
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit { usbPollTimer?.invalidate() }

    // MARK: - Layout Construction

    private func buildLayout() {
        guard let contentView = window?.contentView else { return }
        rootView.wantsLayer = true
        rootView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(rootView)

        sidebarEffectView.material = .sidebar
        sidebarEffectView.blendingMode = .behindWindow
        sidebarEffectView.state = .active
        sidebarEffectView.translatesAutoresizingMaskIntoConstraints = false

        sidebarDivider.cornerRadius = 0
        sidebarDivider.borderWidth = 0
        sidebarDivider.translatesAutoresizingMaskIntoConstraints = false

        mainAreaView.wantsLayer = true
        mainAreaView.translatesAutoresizingMaskIntoConstraints = false

        statusBarView.cornerRadius = 0
        statusBarView.borderWidth = 0
        statusBarView.translatesAutoresizingMaskIntoConstraints = false

        statusBarDivider.cornerRadius = 0
        statusBarDivider.borderWidth = 0
        statusBarDivider.translatesAutoresizingMaskIntoConstraints = false

        rootView.addSubview(sidebarEffectView)
        rootView.addSubview(sidebarDivider)
        rootView.addSubview(mainAreaView)
        rootView.addSubview(statusBarView)
        rootView.addSubview(statusBarDivider)

        NSLayoutConstraint.activate([
            rootView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            rootView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            rootView.topAnchor.constraint(equalTo: contentView.topAnchor),
            rootView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            statusBarView.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            statusBarView.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            statusBarView.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),
            statusBarView.heightAnchor.constraint(equalToConstant: 30),

            statusBarDivider.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            statusBarDivider.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            statusBarDivider.bottomAnchor.constraint(equalTo: statusBarView.topAnchor),
            statusBarDivider.heightAnchor.constraint(equalToConstant: 1),

            sidebarEffectView.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            sidebarEffectView.topAnchor.constraint(equalTo: rootView.topAnchor),
            sidebarEffectView.bottomAnchor.constraint(equalTo: statusBarDivider.topAnchor),
            sidebarEffectView.widthAnchor.constraint(equalToConstant: 238),

            sidebarDivider.leadingAnchor.constraint(equalTo: sidebarEffectView.trailingAnchor),
            sidebarDivider.topAnchor.constraint(equalTo: rootView.topAnchor),
            sidebarDivider.bottomAnchor.constraint(equalTo: statusBarDivider.topAnchor),
            sidebarDivider.widthAnchor.constraint(equalToConstant: 1),

            mainAreaView.leadingAnchor.constraint(equalTo: sidebarDivider.trailingAnchor),
            mainAreaView.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            mainAreaView.topAnchor.constraint(equalTo: rootView.topAnchor),
            mainAreaView.bottomAnchor.constraint(equalTo: statusBarDivider.topAnchor)
        ])

        buildSidebar()
        buildStatusBar()
        buildMainArea()
    }

    private func buildSidebar() {
        brandIconView.image = IMTImageIO.appIcon()
        brandIconView.imageScaling = .scaleProportionallyUpOrDown
        brandIconView.translatesAutoresizingMaskIntoConstraints = false

        brandTitleLabel.font = .systemFont(ofSize: 15, weight: .bold)
        brandTitleLabel.lineBreakMode = .byTruncatingTail
        brandTitleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        brandSubLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        brandSubLabel.lineBreakMode = .byTruncatingTail
        brandSubLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        let brandTextStack = NSStackView(views: [brandTitleLabel, brandSubLabel])
        brandTextStack.orientation = .vertical
        brandTextStack.spacing = 1
        brandTextStack.alignment = .leading
        brandTextStack.translatesAutoresizingMaskIntoConstraints = false

        themeButton.minWidth = 50
        themeButton.target = self
        themeButton.action = #selector(toggleThemeAction)
        themeButton.translatesAutoresizingMaskIntoConstraints = false
        allPillButtons.append(themeButton)

        devicePopup.addItem(withTitle: "No iDevice Connected")
        devicePopup.controlSize = .regular
        devicePopup.target = self
        devicePopup.action = #selector(devicePopupChangedAction)
        devicePopup.translatesAutoresizingMaskIntoConstraints = false

        refreshSidebarButton.image = nil
        refreshSidebarButton.target = self
        refreshSidebarButton.action = #selector(refreshDevicesAction)
        refreshSidebarButton.translatesAutoresizingMaskIntoConstraints = false
        allPillButtons.append(refreshSidebarButton)

        let navStack = NSStackView()
        navStack.orientation = .vertical
        navStack.spacing = 3
        navStack.alignment = .leading
        navStack.translatesAutoresizingMaskIntoConstraints = false

        for (idx, item) in navItems.enumerated() {
            let row = IMTNavRowButton(index: idx, title: item.0, symbolName: item.1)
            row.translatesAutoresizingMaskIntoConstraints = false
            row.onTap = { [weak self] tappedIdx in
                self?.switchTab(to: tappedIdx)
            }
            navRows.append(row)
            navStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: navStack.widthAnchor).isActive = true
        }

        sidebarFooterCard.cornerRadius = 10
        sidebarFooterCard.translatesAutoresizingMaskIntoConstraints = false
        sidebarFooterDot.cornerRadius = 4
        sidebarFooterDot.borderWidth = 0
        sidebarFooterDot.translatesAutoresizingMaskIntoConstraints = false
        sidebarFooterLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        sidebarFooterLabel.lineBreakMode = .byTruncatingTail
        sidebarFooterLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        sidebarFooterLabel.translatesAutoresizingMaskIntoConstraints = false
        sidebarFooterCard.addSubview(sidebarFooterDot)
        sidebarFooterCard.addSubview(sidebarFooterLabel)

        for v in [brandIconView, brandTextStack, themeButton, devicePopup, refreshSidebarButton, navStack, sidebarFooterCard] {
            sidebarEffectView.addSubview(v)
        }

        NSLayoutConstraint.activate([
            brandIconView.leadingAnchor.constraint(equalTo: sidebarEffectView.leadingAnchor, constant: 14),
            brandIconView.topAnchor.constraint(equalTo: sidebarEffectView.topAnchor, constant: 14),
            brandIconView.widthAnchor.constraint(equalToConstant: 36),
            brandIconView.heightAnchor.constraint(equalToConstant: 36),

            themeButton.trailingAnchor.constraint(equalTo: sidebarEffectView.trailingAnchor, constant: -12),
            themeButton.centerYAnchor.constraint(equalTo: brandIconView.centerYAnchor),

            brandTextStack.leadingAnchor.constraint(equalTo: brandIconView.trailingAnchor, constant: 9),
            brandTextStack.trailingAnchor.constraint(lessThanOrEqualTo: themeButton.leadingAnchor, constant: -8),
            brandTextStack.centerYAnchor.constraint(equalTo: brandIconView.centerYAnchor),

            devicePopup.leadingAnchor.constraint(equalTo: sidebarEffectView.leadingAnchor, constant: 12),
            devicePopup.trailingAnchor.constraint(equalTo: sidebarEffectView.trailingAnchor, constant: -12),
            devicePopup.topAnchor.constraint(equalTo: brandIconView.bottomAnchor, constant: 14),

            refreshSidebarButton.leadingAnchor.constraint(equalTo: sidebarEffectView.leadingAnchor, constant: 12),
            refreshSidebarButton.trailingAnchor.constraint(equalTo: sidebarEffectView.trailingAnchor, constant: -12),
            refreshSidebarButton.topAnchor.constraint(equalTo: devicePopup.bottomAnchor, constant: 8),

            navStack.leadingAnchor.constraint(equalTo: sidebarEffectView.leadingAnchor, constant: 10),
            navStack.trailingAnchor.constraint(equalTo: sidebarEffectView.trailingAnchor, constant: -10),
            navStack.topAnchor.constraint(equalTo: refreshSidebarButton.bottomAnchor, constant: 14),

            sidebarFooterCard.leadingAnchor.constraint(equalTo: sidebarEffectView.leadingAnchor, constant: 12),
            sidebarFooterCard.trailingAnchor.constraint(equalTo: sidebarEffectView.trailingAnchor, constant: -12),
            sidebarFooterCard.bottomAnchor.constraint(equalTo: sidebarEffectView.bottomAnchor, constant: -12),
            sidebarFooterCard.heightAnchor.constraint(equalToConstant: 32),

            sidebarFooterDot.leadingAnchor.constraint(equalTo: sidebarFooterCard.leadingAnchor, constant: 10),
            sidebarFooterDot.centerYAnchor.constraint(equalTo: sidebarFooterCard.centerYAnchor),
            sidebarFooterDot.widthAnchor.constraint(equalToConstant: 8),
            sidebarFooterDot.heightAnchor.constraint(equalToConstant: 8),

            sidebarFooterLabel.leadingAnchor.constraint(equalTo: sidebarFooterDot.trailingAnchor, constant: 8),
            sidebarFooterLabel.trailingAnchor.constraint(equalTo: sidebarFooterCard.trailingAnchor, constant: -10),
            sidebarFooterLabel.centerYAnchor.constraint(equalTo: sidebarFooterCard.centerYAnchor)
        ])
    }

    private func buildStatusBar() {
        statusDot.cornerRadius = 4
        statusDot.borderWidth = 0
        statusDot.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 11.5, weight: .medium)
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        statusBarView.addSubview(statusDot)
        statusBarView.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            statusDot.leadingAnchor.constraint(equalTo: statusBarView.leadingAnchor, constant: 14),
            statusDot.centerYAnchor.constraint(equalTo: statusBarView.centerYAnchor),
            statusDot.widthAnchor.constraint(equalToConstant: 8),
            statusDot.heightAnchor.constraint(equalToConstant: 8),

            statusLabel.leadingAnchor.constraint(equalTo: statusDot.trailingAnchor, constant: 8),
            statusLabel.trailingAnchor.constraint(equalTo: statusBarView.trailingAnchor, constant: -14),
            statusLabel.centerYAnchor.constraint(equalTo: statusBarView.centerYAnchor)
        ])
    }

    private func buildMainArea() {
        topBarView.cornerRadius = 0
        topBarView.borderWidth = 0
        topBarView.translatesAutoresizingMaskIntoConstraints = false
        mainAreaView.addSubview(topBarView)

        topBarDivider.cornerRadius = 0
        topBarDivider.borderWidth = 0
        topBarDivider.translatesAutoresizingMaskIntoConstraints = false
        mainAreaView.addSubview(topBarDivider)

        topDeviceTitleLabel.font = .systemFont(ofSize: 14.5, weight: .bold)
        topDeviceTitleLabel.lineBreakMode = .byTruncatingTail
        topDeviceTitleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        topDeviceTitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        topDeviceTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        topStatusBadge.translatesAutoresizingMaskIntoConstraints = false

        topRefreshButton.target = self; topRefreshButton.action = #selector(refreshDevicesAction)
        topVerifyButton.target = self; topVerifyButton.action = #selector(runVerificationAction)
        topBackupButton.target = self; topBackupButton.action = #selector(createBackupAction)
        allPillButtons.append(contentsOf: [topRefreshButton, topVerifyButton, topBackupButton])

        let topBtns = NSStackView(views: [topRefreshButton, topVerifyButton, topBackupButton])
        topBtns.orientation = .horizontal
        topBtns.spacing = 7
        topBtns.setContentHuggingPriority(.required, for: .horizontal)
        topBtns.setContentCompressionResistancePriority(.required, for: .horizontal)
        topBtns.translatesAutoresizingMaskIntoConstraints = false

        topBarView.addSubview(topDeviceTitleLabel)
        topBarView.addSubview(topStatusBadge)
        topBarView.addSubview(topBtns)

        heroSurface.cornerRadius = 16
        heroSurface.translatesAutoresizingMaskIntoConstraints = false
        mainAreaView.addSubview(heroSurface)

        heroBannerView.imageScaling = .scaleAxesIndependently
        heroBannerView.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        heroBannerView.setContentCompressionResistancePriority(.init(1), for: .vertical)
        heroBannerView.setContentHuggingPriority(.init(1), for: .horizontal)
        heroBannerView.setContentHuggingPriority(.init(1), for: .vertical)
        heroBannerView.translatesAutoresizingMaskIntoConstraints = false
        heroSurface.addSubview(heroBannerView)

        heroScrimView.cornerRadius = 0
        heroScrimView.borderWidth = 0
        heroScrimView.translatesAutoresizingMaskIntoConstraints = false
        heroSurface.addSubview(heroScrimView)

        heroIconCard.cornerRadius = 14
        heroIconCard.translatesAutoresizingMaskIntoConstraints = false
        heroIconView.image = IMTImageIO.appIcon()
        heroIconView.imageScaling = .scaleProportionallyUpOrDown
        heroIconView.translatesAutoresizingMaskIntoConstraints = false
        heroIconCard.addSubview(heroIconView)

        heroTitleLabel.font = .systemFont(ofSize: 16.5, weight: .bold)
        heroTitleLabel.lineBreakMode = .byTruncatingTail
        heroTitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        heroSubLabel.font = .systemFont(ofSize: 12, weight: .medium)
        heroSubLabel.maximumNumberOfLines = 2
        heroSubLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let badgeStack = NSStackView(views: [heroBadge1, heroBadge2])
        badgeStack.orientation = .horizontal
        badgeStack.spacing = 6

        let heroTextStack = NSStackView(views: [heroTitleLabel, heroSubLabel, badgeStack])
        heroTextStack.orientation = .vertical
        heroTextStack.spacing = 5
        heroTextStack.alignment = .leading
        heroTextStack.translatesAutoresizingMaskIntoConstraints = false

        heroSurface.addSubview(heroIconCard)
        heroSurface.addSubview(heroTextStack)

        tabContainer.translatesAutoresizingMaskIntoConstraints = false
        mainAreaView.addSubview(tabContainer)

        NSLayoutConstraint.activate([
            topBarView.leadingAnchor.constraint(equalTo: mainAreaView.leadingAnchor),
            topBarView.trailingAnchor.constraint(equalTo: mainAreaView.trailingAnchor),
            topBarView.topAnchor.constraint(equalTo: mainAreaView.topAnchor),
            topBarView.heightAnchor.constraint(equalToConstant: 48),

            topBarDivider.leadingAnchor.constraint(equalTo: mainAreaView.leadingAnchor),
            topBarDivider.trailingAnchor.constraint(equalTo: mainAreaView.trailingAnchor),
            topBarDivider.topAnchor.constraint(equalTo: topBarView.bottomAnchor),
            topBarDivider.heightAnchor.constraint(equalToConstant: 1),

            topBtns.trailingAnchor.constraint(equalTo: topBarView.trailingAnchor, constant: -16),
            topBtns.centerYAnchor.constraint(equalTo: topBarView.centerYAnchor),

            topDeviceTitleLabel.leadingAnchor.constraint(equalTo: topBarView.leadingAnchor, constant: 16),
            topDeviceTitleLabel.centerYAnchor.constraint(equalTo: topBarView.centerYAnchor),
            topStatusBadge.leadingAnchor.constraint(equalTo: topDeviceTitleLabel.trailingAnchor, constant: 8),
            topStatusBadge.centerYAnchor.constraint(equalTo: topBarView.centerYAnchor),
            topStatusBadge.trailingAnchor.constraint(lessThanOrEqualTo: topBtns.leadingAnchor, constant: -10),

            heroSurface.leadingAnchor.constraint(equalTo: mainAreaView.leadingAnchor, constant: 16),
            heroSurface.trailingAnchor.constraint(equalTo: mainAreaView.trailingAnchor, constant: -16),
            heroSurface.topAnchor.constraint(equalTo: topBarDivider.bottomAnchor, constant: 14),
            heroSurface.heightAnchor.constraint(equalToConstant: 108),

            heroBannerView.leadingAnchor.constraint(equalTo: heroSurface.leadingAnchor),
            heroBannerView.trailingAnchor.constraint(equalTo: heroSurface.trailingAnchor),
            heroBannerView.topAnchor.constraint(equalTo: heroSurface.topAnchor),
            heroBannerView.bottomAnchor.constraint(equalTo: heroSurface.bottomAnchor),

            heroScrimView.leadingAnchor.constraint(equalTo: heroSurface.leadingAnchor),
            heroScrimView.trailingAnchor.constraint(equalTo: heroSurface.trailingAnchor),
            heroScrimView.topAnchor.constraint(equalTo: heroSurface.topAnchor),
            heroScrimView.bottomAnchor.constraint(equalTo: heroSurface.bottomAnchor),

            heroIconCard.leadingAnchor.constraint(equalTo: heroSurface.leadingAnchor, constant: 16),
            heroIconCard.centerYAnchor.constraint(equalTo: heroSurface.centerYAnchor),
            heroIconCard.widthAnchor.constraint(equalToConstant: 56),
            heroIconCard.heightAnchor.constraint(equalToConstant: 56),
            heroIconView.leadingAnchor.constraint(equalTo: heroIconCard.leadingAnchor, constant: 6),
            heroIconView.trailingAnchor.constraint(equalTo: heroIconCard.trailingAnchor, constant: -6),
            heroIconView.topAnchor.constraint(equalTo: heroIconCard.topAnchor, constant: 6),
            heroIconView.bottomAnchor.constraint(equalTo: heroIconCard.bottomAnchor, constant: -6),

            heroTextStack.leadingAnchor.constraint(equalTo: heroIconCard.trailingAnchor, constant: 14),
            heroTextStack.trailingAnchor.constraint(equalTo: heroSurface.trailingAnchor, constant: -16),
            heroTextStack.centerYAnchor.constraint(equalTo: heroSurface.centerYAnchor),

            tabContainer.leadingAnchor.constraint(equalTo: mainAreaView.leadingAnchor, constant: 16),
            tabContainer.trailingAnchor.constraint(equalTo: mainAreaView.trailingAnchor, constant: -16),
            tabContainer.topAnchor.constraint(equalTo: heroSurface.bottomAnchor, constant: 14),
            tabContainer.bottomAnchor.constraint(equalTo: mainAreaView.bottomAnchor, constant: -14)
        ])

        tabViews = [
            buildOverviewTab(),
            buildVerifyTab(),
            buildAppsTab(),
            buildMediaTab(),
            buildFilesTab(),
            buildSmartFlashTab(),
            buildBackupTab(),
            buildToolboxTab(),
            buildSyslogTab()
        ]
        for (idx, view) in tabViews.enumerated() {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.isHidden = (idx != 0)
            tabContainer.addSubview(view)
            NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo: tabContainer.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: tabContainer.trailingAnchor),
                view.topAnchor.constraint(equalTo: tabContainer.topAnchor),
                view.bottomAnchor.constraint(equalTo: tabContainer.bottomAnchor)
            ])
        }
    }

    // MARK: - Module 0: iDevice Overview

    private func buildOverviewTab() -> NSView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let doc = IMTFlippedView()
        doc.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = doc

        let grid = NSStackView()
        grid.orientation = .vertical
        grid.spacing = 12
        grid.alignment = .leading
        grid.translatesAutoresizingMaskIntoConstraints = false
        doc.addSubview(grid)

        let row1 = NSStackView()
        row1.orientation = .horizontal
        row1.distribution = .fillEqually
        row1.spacing = 12
        row1.addArrangedSubview(makeSpecCard(title: "Device Identity", keys: [
            ("model", "Model"), ("ios", "iOS / Build"), ("region", "Sales Region"),
            ("origin", "Unit Origin"), ("activation", "Activation"), ("platform", "Chip / CPU")
        ]))
        row1.addArrangedSubview(makeSpecCard(title: "Hardware Identifiers", keys: [
            ("serial", "Serial Number"), ("udid", "UDID"), ("ecid", "Chip ECID"),
            ("imei", "IMEI"), ("wifi", "Wi-Fi MAC"), ("conn", "Connection")
        ]))

        let row2 = NSStackView()
        row2.orientation = .horizontal
        row2.distribution = .fillEqually
        row2.spacing = 12
        row2.addArrangedSubview(makeMeterCard(title: "Flash Storage", bar: storageBar, label: storageStatLabel))
        row2.addArrangedSubview(makeMeterCard(title: "Original Battery Health & Cycles", bar: batteryBar, label: batteryStatLabel))

        grid.addArrangedSubview(row1)
        grid.addArrangedSubview(row2)

        NSLayoutConstraint.activate([
            doc.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            grid.leadingAnchor.constraint(equalTo: doc.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: doc.trailingAnchor),
            grid.topAnchor.constraint(equalTo: doc.topAnchor),
            grid.bottomAnchor.constraint(equalTo: doc.bottomAnchor, constant: -8),
            row1.widthAnchor.constraint(equalTo: grid.widthAnchor),
            row2.widthAnchor.constraint(equalTo: grid.widthAnchor)
        ])
        return scroll
    }

    private func makeSpecCard(title: String, keys: [(String, String)]) -> IMTSurfaceView {
        let card = IMTSurfaceView()
        card.cornerRadius = 14
        surfaceCards.append(card)

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 6
        stack.alignment = .leading
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        let header = NSTextField(labelWithString: title)
        header.font = .systemFont(ofSize: 13.5, weight: .bold)
        sectionHeaders.append(header)
        stack.addArrangedSubview(header)

        for (key, labelText) in keys {
            let row = NSStackView()
            row.orientation = .horizontal
            row.spacing = 8
            row.translatesAutoresizingMaskIntoConstraints = false

            let k = NSTextField(labelWithString: labelText)
            k.font = .systemFont(ofSize: 12, weight: .medium)
            k.setContentHuggingPriority(.required, for: .horizontal)
            k.widthAnchor.constraint(equalToConstant: 88).isActive = true
            secondaryLabels.append(k)

            let v = NSTextField(labelWithString: "—")
            v.font = .monospacedSystemFont(ofSize: 12, weight: .semibold)
            v.lineBreakMode = .byTruncatingMiddle
            v.isSelectable = true
            v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            overviewSpecLabels[key] = v

            row.addArrangedSubview(k)
            row.addArrangedSubview(v)
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 15),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -15),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 13),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -13)
        ])
        return card
    }

    private func makeMeterCard(title: String, bar: IMTProgressBar, label: NSTextField) -> IMTSurfaceView {
        let card = IMTSurfaceView()
        card.cornerRadius = 14
        surfaceCards.append(card)

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 9
        stack.alignment = .leading
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        let header = NSTextField(labelWithString: title)
        header.font = .systemFont(ofSize: 13.5, weight: .bold)
        sectionHeaders.append(header)

        bar.translatesAutoresizingMaskIntoConstraints = false
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.maximumNumberOfLines = 0
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        secondaryLabels.append(label)

        stack.addArrangedSubview(header)
        stack.addArrangedSubview(bar)
        stack.addArrangedSubview(label)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 15),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -15),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 13),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -13),
            bar.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        return card
    }

    // MARK: - Module 1: Verify & Original Battery Health KPI Strip

    private func makeKPICard(title: String, symbol: String, valueLabel: NSTextField, accentKey: String) -> IMTSurfaceView {
        let card = IMTSurfaceView()
        card.cornerRadius = 12
        surfaceCards.append(card)

        let accentStrip = IMTSurfaceView()
        accentStrip.cornerRadius = 0
        accentStrip.borderWidth = 0
        accentStrip.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(accentStrip)

        let iconCfg = NSImage.SymbolConfiguration(pointSize: 11, weight: .bold)
        let iconView = NSImageView()
        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?.withSymbolConfiguration(iconCfg)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        kpiAccentStrips.append((accentStrip, iconView, accentKey))

        let t = NSTextField(labelWithString: title)
        t.font = .systemFont(ofSize: 10, weight: .bold)
        secondaryLabels.append(t)

        let titleRow = NSStackView(views: [iconView, t])
        titleRow.orientation = .horizontal
        titleRow.spacing = 5
        titleRow.alignment = .centerY

        valueLabel.font = .systemFont(ofSize: 16, weight: .heavy)
        valueLabel.lineBreakMode = .byTruncatingTail
        sectionHeaders.append(valueLabel)

        let s = NSStackView(views: [titleRow, valueLabel])
        s.orientation = .vertical
        s.spacing = 4
        s.alignment = .leading
        s.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(s)

        NSLayoutConstraint.activate([
            accentStrip.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            accentStrip.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            accentStrip.topAnchor.constraint(equalTo: card.topAnchor),
            accentStrip.heightAnchor.constraint(equalToConstant: 3),

            s.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            s.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            s.topAnchor.constraint(equalTo: accentStrip.bottomAnchor, constant: 8),
            s.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -9)
        ])
        return card
    }

    private func buildVerifyTab() -> NSView {
        let container = NSView()
        verifyScoreCard.cornerRadius = 14
        verifyScoreCard.translatesAutoresizingMaskIntoConstraints = false
        surfaceCards.append(verifyScoreCard)

        verifyScoreLabel.font = .systemFont(ofSize: 18, weight: .heavy)
        verifyVerdictLabel.font = .systemFont(ofSize: 11.5, weight: .medium)
        verifyVerdictLabel.lineBreakMode = .byTruncatingTail
        verifyVerdictLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let leftStack = NSStackView(views: [verifyScoreLabel, verifyVerdictLabel])
        leftStack.orientation = .vertical
        leftStack.spacing = 2
        leftStack.alignment = .leading
        leftStack.translatesAutoresizingMaskIntoConstraints = false

        verifyRunBtn.target = self; verifyRunBtn.action = #selector(runVerificationAction)
        verifyIPSBtn.target = self; verifyIPSBtn.action = #selector(importAnalyticsIPSAction)
        verifyHTMLBtn.target = self; verifyHTMLBtn.action = #selector(exportVerificationHTMLAction)
        verifyTXTBtn.target = self; verifyTXTBtn.action = #selector(exportVerificationTXTAction)
        allPillButtons.append(contentsOf: [verifyRunBtn, verifyIPSBtn, verifyHTMLBtn, verifyTXTBtn])

        let btns = NSStackView(views: [verifyRunBtn, verifyIPSBtn, verifyHTMLBtn, verifyTXTBtn])
        btns.orientation = .horizontal
        btns.spacing = 6
        btns.setContentHuggingPriority(.required, for: .horizontal)
        btns.setContentCompressionResistancePriority(.required, for: .horizontal)
        btns.translatesAutoresizingMaskIntoConstraints = false

        verifyScoreCard.addSubview(leftStack)
        verifyScoreCard.addSubview(btns)

        let kpiRow = NSStackView(views: [
            makeKPICard(title: "ORIGINAL HEALTH", symbol: "heart.fill", valueLabel: kpiHealthVal, accentKey: "success"),
            makeKPICard(title: "CYCLE COUNT", symbol: "arrow.triangle.2.circlepath", valueLabel: kpiCycleVal, accentKey: "accent"),
            makeKPICard(title: "REAL / DESIGN", symbol: "bolt.batteryblock.fill", valueLabel: kpiCapVal, accentKey: "purple"),
            makeKPICard(title: "TEMP & VOLTAGE", symbol: "thermometer.medium", valueLabel: kpiTempVal, accentKey: "warning")
        ])
        kpiRow.orientation = .horizontal
        kpiRow.distribution = .fillEqually
        kpiRow.spacing = 10
        kpiRow.translatesAutoresizingMaskIntoConstraints = false

        let scroll = makeTableScroll(
            table: verifyTableView, tag: 200,
            columns: [("comp", "Component", 145), ("val", "Detected Value", 210), ("status", "Status", 72), ("note", "Assessment", 230)]
        )
        container.addSubview(verifyScoreCard)
        container.addSubview(kpiRow)
        container.addSubview(scroll)

        NSLayoutConstraint.activate([
            verifyScoreCard.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            verifyScoreCard.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            verifyScoreCard.topAnchor.constraint(equalTo: container.topAnchor),
            verifyScoreCard.heightAnchor.constraint(equalToConstant: 60),
            btns.trailingAnchor.constraint(equalTo: verifyScoreCard.trailingAnchor, constant: -14),
            btns.centerYAnchor.constraint(equalTo: verifyScoreCard.centerYAnchor),
            leftStack.leadingAnchor.constraint(equalTo: verifyScoreCard.leadingAnchor, constant: 15),
            leftStack.trailingAnchor.constraint(lessThanOrEqualTo: btns.leadingAnchor, constant: -10),
            leftStack.centerYAnchor.constraint(equalTo: verifyScoreCard.centerYAnchor),

            kpiRow.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            kpiRow.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            kpiRow.topAnchor.constraint(equalTo: verifyScoreCard.bottomAnchor, constant: 10),

            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: kpiRow.bottomAnchor, constant: 10),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }

    // MARK: - Module 2: Apps Manager

    private func buildAppsTab() -> NSView {
        let container = NSView()
        appSearchField.placeholderString = "Filter apps by name or bundle ID..."
        appSearchField.target = self; appSearchField.action = #selector(filterAppsAction)
        appSearchField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        appSearchField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        appsRefreshBtn.target = self; appsRefreshBtn.action = #selector(loadAppsAction)
        appsInstallBtn.target = self; appsInstallBtn.action = #selector(installIPAAction)
        appsLaunchBtn.target = self; appsLaunchBtn.action = #selector(launchAppAction)
        appsUninstallBtn.target = self; appsUninstallBtn.action = #selector(uninstallAppAction)
        allPillButtons.append(contentsOf: [appsRefreshBtn, appsInstallBtn, appsLaunchBtn, appsUninstallBtn])

        let topRow = NSStackView(views: [appSearchField, appsRefreshBtn, appsInstallBtn, appsLaunchBtn, appsUninstallBtn])
        topRow.orientation = .horizontal
        topRow.spacing = 6
        topRow.translatesAutoresizingMaskIntoConstraints = false

        let scroll = makeTableScroll(
            table: appsTableView, tag: 300,
            columns: [("name", "App Name", 170), ("bundle", "Bundle Identifier", 240), ("ver", "Version", 80), ("type", "Type", 70)]
        )
        container.addSubview(topRow)
        container.addSubview(scroll)

        NSLayoutConstraint.activate([
            topRow.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            topRow.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            topRow.topAnchor.constraint(equalTo: container.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topRow.bottomAnchor, constant: 10),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }

    // MARK: - Module 3: Media & Photos

    private func buildMediaTab() -> NSView {
        let container = NSView()
        mediaCatPill.translatesAutoresizingMaskIntoConstraints = false
        mediaCatPill.onSelect = { [weak self] idx in
            let cats = ["All", "Photos", "Videos", "Music", "Ringtones", "Books"]
            self?.selectedMediaCategory = cats[idx]
            self?.refreshMediaList()
        }

        mediaImportDCIMBtn.target = self; mediaImportDCIMBtn.action = #selector(openImageCaptureAction)
        mediaHeicBtn.target = self; mediaHeicBtn.action = #selector(convertHEICAction)
        mediaRingtoneBtn.target = self; mediaRingtoneBtn.action = #selector(makeRingtoneAction)
        allPillButtons.append(contentsOf: [mediaImportDCIMBtn, mediaHeicBtn, mediaRingtoneBtn])

        let actionRow = NSStackView(views: [mediaImportDCIMBtn, mediaHeicBtn, mediaRingtoneBtn])
        actionRow.orientation = .horizontal
        actionRow.spacing = 6
        actionRow.translatesAutoresizingMaskIntoConstraints = false

        let scroll = makeTableScroll(
            table: mediaTableView, tag: 350,
            columns: [("name", "Media File", 230), ("cat", "Category", 90), ("size", "Size", 90), ("mod", "Modified", 150)]
        )
        mediaTableView.doubleAction = #selector(mediaDoubleClickAction)
        mediaTableView.target = self

        container.addSubview(mediaCatPill)
        container.addSubview(actionRow)
        container.addSubview(scroll)

        NSLayoutConstraint.activate([
            mediaCatPill.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            mediaCatPill.topAnchor.constraint(equalTo: container.topAnchor),
            actionRow.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            actionRow.topAnchor.constraint(equalTo: mediaCatPill.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: actionRow.bottomAnchor, constant: 10),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }

    // MARK: - Module 4: Files & Data

    private func buildFilesTab() -> NSView {
        let container = NSView()
        filesPathLabel.font = .monospacedSystemFont(ofSize: 12, weight: .semibold)
        filesPathLabel.lineBreakMode = .byTruncatingMiddle
        filesPathLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        filesPathLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        filesUpBtn.target = self; filesUpBtn.action = #selector(filesGoUpAction)
        filesImportBtn.target = self; filesImportBtn.action = #selector(filesImportAction)
        filesNewFolderBtn.target = self; filesNewFolderBtn.action = #selector(filesNewFolderAction)
        filesRevealBtn.target = self; filesRevealBtn.action = #selector(filesRevealAction)
        filesDeleteBtn.target = self; filesDeleteBtn.action = #selector(filesDeleteAction)
        allPillButtons.append(contentsOf: [filesUpBtn, filesImportBtn, filesNewFolderBtn, filesRevealBtn, filesDeleteBtn])

        let topRow = NSStackView(views: [filesPathLabel, filesUpBtn, filesImportBtn, filesNewFolderBtn, filesRevealBtn, filesDeleteBtn])
        topRow.orientation = .horizontal
        topRow.spacing = 6
        topRow.translatesAutoresizingMaskIntoConstraints = false

        let scroll = makeTableScroll(
            table: filesTableView, tag: 400,
            columns: [("name", "Name", 240), ("type", "Kind", 80), ("size", "Size", 90), ("mod", "Modified", 150)]
        )
        filesTableView.doubleAction = #selector(filesDoubleClickAction)
        filesTableView.target = self

        container.addSubview(topRow)
        container.addSubview(scroll)

        NSLayoutConstraint.activate([
            topRow.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            topRow.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            topRow.topAnchor.constraint(equalTo: container.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topRow.bottomAnchor, constant: 10),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }

    // MARK: - Module 5: Smart Flash & IPSW

    private func buildSmartFlashTab() -> NSView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let doc = IMTFlippedView()
        doc.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = doc

        let vStack = NSStackView()
        vStack.orientation = .vertical
        vStack.spacing = 12
        vStack.alignment = .leading
        vStack.translatesAutoresizingMaskIntoConstraints = false
        doc.addSubview(vStack)

        let ipswCard = IMTSurfaceView()
        ipswCard.cornerRadius = 14
        surfaceCards.append(ipswCard)
        let h1 = NSTextField(labelWithString: "IPSW Firmware Inspector & SHA-256 Verifier")
        h1.font = .systemFont(ofSize: 13.5, weight: .bold)
        sectionHeaders.append(h1)

        ipswResultLabel.font = .systemFont(ofSize: 12, weight: .regular)
        ipswResultLabel.maximumNumberOfLines = 0
        ipswResultLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        secondaryLabels.append(ipswResultLabel)

        let b1 = IMTPillButton(title: "Select & Verify .ipsw", style: .primary, target: self, action: #selector(inspectIPSWAction))
        let b2 = IMTPillButton(title: "Open Finder Restore", style: .success, target: self, action: #selector(openFinderSyncAction))
        let b3 = IMTPillButton(title: "IPSW Downloads", style: .secondary, target: self, action: #selector(openIPSWWebAction))
        allPillButtons.append(contentsOf: [b1, b2, b3])
        let bRow = NSStackView(views: [b1, b2, b3])
        bRow.orientation = .horizontal
        bRow.spacing = 8

        let s1 = NSStackView(views: [h1, ipswResultLabel, bRow])
        s1.orientation = .vertical
        s1.spacing = 9
        s1.alignment = .leading
        s1.translatesAutoresizingMaskIntoConstraints = false
        ipswCard.addSubview(s1)
        NSLayoutConstraint.activate([
            s1.leadingAnchor.constraint(equalTo: ipswCard.leadingAnchor, constant: 15),
            s1.trailingAnchor.constraint(equalTo: ipswCard.trailingAnchor, constant: -15),
            s1.topAnchor.constraint(equalTo: ipswCard.topAnchor, constant: 13),
            s1.bottomAnchor.constraint(equalTo: ipswCard.bottomAnchor, constant: -13)
        ])

        let recCard = IMTSurfaceView()
        recCard.cornerRadius = 14
        surfaceCards.append(recCard)
        let h2 = NSTextField(labelWithString: "Recovery & DFU Mode Monitor")
        h2.font = .systemFont(ofSize: 13.5, weight: .bold)
        sectionHeaders.append(h2)

        flashModeLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        flashModeLabel.maximumNumberOfLines = 0
        flashModeLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        secondaryLabels.append(flashModeLabel)

        let guide = NSTextField(wrappingLabelWithString: "• Face ID iPhones (iPhone X–16e): Quickly press Volume Up, then Volume Down, then press and hold Side button until Recovery screen appears.\n• Official macOS Restore: Hold Option (⌥) and click 'Restore iPhone' in Finder to flash your verified .ipsw file safely.")
        guide.font = .systemFont(ofSize: 12, weight: .regular)
        guide.maximumNumberOfLines = 0
        guide.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        secondaryLabels.append(guide)

        let s2 = NSStackView(views: [h2, flashModeLabel, guide])
        s2.orientation = .vertical
        s2.spacing = 9
        s2.alignment = .leading
        s2.translatesAutoresizingMaskIntoConstraints = false
        recCard.addSubview(s2)
        NSLayoutConstraint.activate([
            s2.leadingAnchor.constraint(equalTo: recCard.leadingAnchor, constant: 15),
            s2.trailingAnchor.constraint(equalTo: recCard.trailingAnchor, constant: -15),
            s2.topAnchor.constraint(equalTo: recCard.topAnchor, constant: 13),
            s2.bottomAnchor.constraint(equalTo: recCard.bottomAnchor, constant: -13)
        ])

        vStack.addArrangedSubview(ipswCard)
        vStack.addArrangedSubview(recCard)

        NSLayoutConstraint.activate([
            doc.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            vStack.leadingAnchor.constraint(equalTo: doc.leadingAnchor),
            vStack.trailingAnchor.constraint(equalTo: doc.trailingAnchor),
            vStack.topAnchor.constraint(equalTo: doc.topAnchor),
            vStack.bottomAnchor.constraint(equalTo: doc.bottomAnchor, constant: -8),
            ipswCard.widthAnchor.constraint(equalTo: vStack.widthAnchor),
            recCard.widthAnchor.constraint(equalTo: vStack.widthAnchor)
        ])
        return scroll
    }

    // MARK: - Module 6: Backup & Restore

    private func buildBackupTab() -> NSView {
        let container = NSView()
        backupCreateBtn.target = self; backupCreateBtn.action = #selector(createBackupAction)
        backupScanFinderBtn.target = self; backupScanFinderBtn.action = #selector(scanFinderBackupsAction)
        backupOpenDirBtn.target = self; backupOpenDirBtn.action = #selector(openBackupsFolderAction)
        backupDeleteBtn.target = self; backupDeleteBtn.action = #selector(deleteBackupAction)
        allPillButtons.append(contentsOf: [backupCreateBtn, backupScanFinderBtn, backupOpenDirBtn, backupDeleteBtn])

        let topRow = NSStackView(views: [backupCreateBtn, backupScanFinderBtn, backupOpenDirBtn, backupDeleteBtn])
        topRow.orientation = .horizontal
        topRow.spacing = 6
        topRow.translatesAutoresizingMaskIntoConstraints = false

        let scroll = makeTableScroll(
            table: backupTableView, tag: 500,
            columns: [("dev", "Device", 150), ("ios", "iOS", 70), ("size", "Size", 80), ("date", "Created", 145), ("status", "Type", 125)]
        )
        container.addSubview(topRow)
        container.addSubview(scroll)

        NSLayoutConstraint.activate([
            topRow.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            topRow.topAnchor.constraint(equalTo: container.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topRow.bottomAnchor, constant: 10),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }

    // MARK: - Module 7: Complete 3uTools 12-Tool Toolbox

    private func buildToolboxTab() -> NSView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let doc = IMTFlippedView()
        doc.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = doc

        let vStack = NSStackView()
        vStack.orientation = .vertical
        vStack.spacing = 12
        vStack.alignment = .leading
        vStack.translatesAutoresizingMaskIntoConstraints = false
        doc.addSubview(vStack)

        let tools: [(String, String, String, IMTPillButton.Style, Selector)] = [
            ("Ringtone Maker (.m4r)", "Convert MP3, WAV, M4A, or AIFF to Apple iPhone ringtones via macOS afconvert.", "Make Ringtone", .primary, #selector(makeRingtoneAction)),
            ("HEIC → JPG / PNG Converter", "Batch convert iPhone HEIC photos to standard JPG or PNG via native Apple ImageIO.", "Convert HEIC", .success, #selector(convertHEICAction)),
            ("Original Battery (.ips)", "Read true BMS Battery Health & Cycle Count from iPhone Analytics (.ips) even for aftermarket batteries.", "Import .ips", .warning, #selector(importAnalyticsIPSAction)),
            ("Photo Compressor", "Compress large iPhone photos natively with ImageIO to reclaim storage space.", "Compress Photos", .secondary, #selector(compressPhotosAction)),
            ("Audio Converter (.m4a)", "Convert audio tracks into high-bitrate 256kbps AAC (.m4a) for iPhone playback.", "Convert Audio", .secondary, #selector(convertAudioAction)),
            ("Virtual Location (.gpx)", "Generate Apple Xcode-compatible .gpx GPS waypoint files for location testing.", "Create GPX", .primary, #selector(createVirtualLocationAction)),
            ("Import iPhone Photos", "Launch macOS Image Capture for full-speed USB DCIM photo & video import.", "Open Capture", .success, #selector(openImageCaptureAction)),
            ("Finder Sync & Restore", "Open native macOS Finder iPhone Sync, Music, Files, and IPSW Restore manager.", "Open Finder", .secondary, #selector(openFinderSyncAction)),
            ("Real-Time Screen Mirror", "Launch QuickTime Player for zero-lag USB iPhone screen mirroring & recording.", "Open QuickTime", .secondary, #selector(openQuickTimeAction)),
            ("Reboot iDevice", "Send a clean native restart command to the selected USB-paired iPhone or iPad.", "Reboot Device", .warning, #selector(rebootDeviceAction)),
            ("Crash Logs Viewer", "Open macOS MobileDevice CrashReporter logs folder in Finder for diagnostics.", "Open Crash Logs", .secondary, #selector(openCrashLogsAction)),
            ("Clean Temp Caches", "Sweep temporary iMacTools cache files from macOS temporary directories.", "Clean Caches", .warning, #selector(cleanCachesAction))
        ]

        for idx in stride(from: 0, to: tools.count, by: 2) {
            let row = NSStackView()
            row.orientation = .horizontal
            row.distribution = .fillEqually
            row.spacing = 12
            row.translatesAutoresizingMaskIntoConstraints = false
            row.addArrangedSubview(makeToolboxCard(tools[idx]))
            if idx + 1 < tools.count {
                row.addArrangedSubview(makeToolboxCard(tools[idx + 1]))
            }
            vStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: vStack.widthAnchor).isActive = true
        }

        NSLayoutConstraint.activate([
            doc.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            vStack.leadingAnchor.constraint(equalTo: doc.leadingAnchor),
            vStack.trailingAnchor.constraint(equalTo: doc.trailingAnchor),
            vStack.topAnchor.constraint(equalTo: doc.topAnchor),
            vStack.bottomAnchor.constraint(equalTo: doc.bottomAnchor, constant: -8)
        ])
        return scroll
    }

    private func makeToolboxCard(_ spec: (String, String, String, IMTPillButton.Style, Selector)) -> IMTSurfaceView {
        let card = IMTSurfaceView()
        card.cornerRadius = 14
        surfaceCards.append(card)

        let title = NSTextField(labelWithString: spec.0)
        title.font = .systemFont(ofSize: 13, weight: .bold)
        sectionHeaders.append(title)

        let desc = NSTextField(wrappingLabelWithString: spec.1)
        desc.font = .systemFont(ofSize: 11.5, weight: .regular)
        desc.maximumNumberOfLines = 0
        desc.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        secondaryLabels.append(desc)

        let btn = IMTPillButton(title: spec.2, style: spec.3, target: self, action: spec.4)
        allPillButtons.append(btn)

        let stack = NSStackView(views: [title, desc, btn])
        stack.orientation = .vertical
        stack.spacing = 8
        stack.alignment = .leading
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 15),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -15),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 13),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -13)
        ])
        return card
    }

    // MARK: - Module 8: Realtime Syslog Console

    private func buildSyslogTab() -> NSView {
        let container = NSView()
        syslogFilterField.placeholderString = "Filter logs..."
        syslogFilterField.target = self; syslogFilterField.action = #selector(filterSyslogAction)
        syslogFilterField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        syslogFilterField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        syslogStartBtn.target = self; syslogStartBtn.action = #selector(startSyslogAction)
        syslogStopBtn.target = self; syslogStopBtn.action = #selector(stopSyslogAction)
        syslogStopBtn.isEnabled = false
        syslogClearBtn.target = self; syslogClearBtn.action = #selector(clearSyslogAction)
        syslogExportBtn.target = self; syslogExportBtn.action = #selector(exportSyslogAction)
        allPillButtons.append(contentsOf: [syslogStartBtn, syslogStopBtn, syslogClearBtn, syslogExportBtn])

        let topRow = NSStackView(views: [syslogFilterField, syslogStartBtn, syslogStopBtn, syslogClearBtn, syslogExportBtn])
        topRow.orientation = .horizontal
        topRow.spacing = 6
        topRow.translatesAutoresizingMaskIntoConstraints = false

        syslogTextView.frame = NSRect(x: 0, y: 0, width: 640, height: 320)
        syslogTextView.minSize = NSSize(width: 0, height: 0)
        syslogTextView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        syslogTextView.isVerticallyResizable = true
        syslogTextView.isHorizontallyResizable = false
        syslogTextView.autoresizingMask = [.width]
        syslogTextView.textContainer?.containerSize = NSSize(width: 640, height: CGFloat.greatestFiniteMagnitude)
        syslogTextView.textContainer?.widthTracksTextView = true
        syslogTextView.isEditable = false
        syslogTextView.isSelectable = true
        syslogTextView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        syslogTextView.string = syslogBuffer

        syslogScrollView.documentView = syslogTextView
        syslogScrollView.hasVerticalScroller = true
        syslogScrollView.borderType = .noBorder
        syslogScrollView.wantsLayer = true
        syslogScrollView.layer?.cornerRadius = 12
        syslogScrollView.layer?.borderWidth = 1
        syslogScrollView.layer?.masksToBounds = true
        syslogScrollView.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(topRow)
        container.addSubview(syslogScrollView)

        NSLayoutConstraint.activate([
            topRow.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            topRow.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            topRow.topAnchor.constraint(equalTo: container.topAnchor),
            syslogScrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            syslogScrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            syslogScrollView.topAnchor.constraint(equalTo: topRow.bottomAnchor, constant: 10),
            syslogScrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }

    private func makeTableScroll(table: NSTableView, tag: Int, columns: [(String, String, CGFloat)]) -> NSScrollView {
        for (id, title, width) in columns {
            let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            col.title = title
            col.width = width
            col.minWidth = 60
            table.addTableColumn(col)
        }
        table.usesAlternatingRowBackgroundColors = false
        table.gridStyleMask = [.solidHorizontalGridLineMask]
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.rowHeight = 29
        table.delegate = self
        table.dataSource = self
        table.tag = tag

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = 12
        scroll.layer?.borderWidth = 1
        scroll.layer?.masksToBounds = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        tableScrollViews.append(scroll)
        return scroll
    }

    // MARK: - Theme & Navigation Styling

    func applyTheme() {
        let appearance = NSAppearance(named: theme.isDark ? .darkAqua : .aqua)
        window?.appearance = appearance
        window?.backgroundColor = theme.windowBg
        sidebarEffectView.appearance = appearance
        rootView.layer?.backgroundColor = theme.windowBg.cgColor
        mainAreaView.layer?.backgroundColor = theme.windowBg.cgColor

        sidebarDivider.fillColor = theme.divider
        topBarView.fillColor = theme.cardBg
        topBarDivider.fillColor = theme.divider
        statusBarView.fillColor = theme.cardBg
        statusBarDivider.fillColor = theme.divider

        brandTitleLabel.textColor = theme.textPrimary
        brandSubLabel.textColor = theme.accent
        sidebarFooterCard.fillColor = theme.cardBg.withAlphaComponent(theme.isDark ? 0.65 : 0.85)
        sidebarFooterCard.borderColor = theme.border
        sidebarFooterDot.fillColor = theme.success
        sidebarFooterLabel.textColor = theme.textSecondary

        statusDot.fillColor = selectedDevice?.isOnline == true ? theme.success : theme.accent
        topDeviceTitleLabel.textColor = theme.textPrimary
        statusLabel.textColor = theme.textSecondary

        heroSurface.fillColor = theme.cardBg
        heroSurface.borderColor = theme.border
        heroBannerView.image = IMTImageIO.heroBanner(isDark: theme.isDark)
        heroScrimView.fillColor = theme.heroScrim
        heroIconCard.fillColor = theme.cardBg
        heroIconCard.borderColor = theme.border
        heroTitleLabel.textColor = theme.textPrimary
        heroSubLabel.textColor = theme.textSecondary
        heroBadge1.style(fg: theme.accent, bg: theme.accent.withAlphaComponent(theme.isDark ? 0.22 : 0.13))
        heroBadge2.style(fg: theme.success, bg: theme.success.withAlphaComponent(theme.isDark ? 0.22 : 0.13))
        topStatusBadge.style(
            fg: selectedDevice?.isOnline == true ? theme.success : theme.warning,
            bg: (selectedDevice?.isOnline == true ? theme.success : theme.warning).withAlphaComponent(theme.isDark ? 0.22 : 0.13)
        )

        themeButton.image = nil
        themeButton.title = theme.isDark ? "Light" : "Dark"
        for b in allPillButtons { b.theme = theme }
        mediaCatPill.theme = theme

        for c in surfaceCards {
            c.fillColor = theme.cardBg
            c.borderColor = theme.border
        }
        for (strip, icon, key) in kpiAccentStrips {
            let col: NSColor
            switch key {
            case "success": col = theme.success
            case "purple": col = theme.purple
            case "warning": col = theme.warning
            default: col = theme.accent
            }
            strip.fillColor = col
            icon.contentTintColor = col
        }
        for h in sectionHeaders { h.textColor = theme.textPrimary }
        for k in secondaryLabels { k.textColor = theme.textSecondary }
        for (_, v) in overviewSpecLabels { v.textColor = theme.textPrimary }

        storageBar.trackColor = theme.elevatedBg
        storageBar.barColor = theme.accent
        batteryBar.trackColor = theme.elevatedBg
        batteryBar.barColor = theme.success

        verifyScoreLabel.textColor = theme.accent
        verifyVerdictLabel.textColor = theme.textPrimary
        filesPathLabel.textColor = theme.textPrimary

        for scroll in tableScrollViews {
            scroll.drawsBackground = true
            scroll.backgroundColor = theme.cardBg
            scroll.layer?.borderColor = theme.border.cgColor
        }
        for table in [verifyTableView, appsTableView, mediaTableView, filesTableView, backupTableView] {
            table.backgroundColor = theme.cardBg
            table.gridColor = theme.divider
            table.reloadData()
        }

        syslogScrollView.layer?.borderColor = theme.border.cgColor
        syslogTextView.backgroundColor = theme.logBg
        syslogTextView.textColor = theme.logText

        styleNavRows()
    }

    func styleNavRows() {
        for (idx, row) in navRows.enumerated() {
            row.isSelected = (idx == activeNavIndex)
            row.theme = theme
        }
    }

    func switchTab(to index: Int) {
        guard index >= 0 && index < tabViews.count else { return }
        activeNavIndex = index
        for (i, v) in tabViews.enumerated() { v.isHidden = (i != index) }
        styleNavRows()
        if index == 2 && installedApps.isEmpty && selectedDevice != nil {
            loadAppsAction()
        } else if index == 3 {
            refreshMediaList()
        } else if index == 4 {
            refreshFilesList()
        } else if index == 6 {
            reloadBackupsList()
        }
    }
}
