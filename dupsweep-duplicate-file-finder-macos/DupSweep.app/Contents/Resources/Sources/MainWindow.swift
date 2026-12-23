import Foundation
import AppKit
import QuickLookUI

// MARK: - Sidebar Navigation Button

final class DSSidebarButton: NSView {
    let viewId: String
    private let iconLabel = NSTextField(labelWithString: "")
    private let titleLabel = NSTextField(labelWithString: "")
    private let badgeLabel = NSTextField(labelWithString: "")
    private var isSelected = false
    private var isHovered = false
    var onClick: ((String) -> Void)?

    init(viewId: String, symbol: String, title: String) {
        self.viewId = viewId
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8

        iconLabel.stringValue = symbol
        iconLabel.font = .systemFont(ofSize: 13.5, weight: .medium)
        iconLabel.alignment = .center
        iconLabel.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        badgeLabel.font = .monospacedDigitSystemFont(ofSize: 10.5, weight: .bold)
        badgeLabel.alignment = .center
        badgeLabel.wantsLayer = true
        badgeLabel.layer?.cornerRadius = 8
        badgeLabel.layer?.backgroundColor = NSColor(hex: "#1E96EB").cgColor
        badgeLabel.textColor = .white
        badgeLabel.isHidden = true
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false

        [iconLabel, titleLabel, badgeLabel].forEach { addSubview($0) }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 34),
            iconLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            iconLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconLabel.widthAnchor.constraint(equalToConstant: 20),

            titleLabel.leadingAnchor.constraint(equalTo: iconLabel.trailingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: badgeLabel.leadingAnchor, constant: -6),

            badgeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            badgeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            badgeLabel.heightAnchor.constraint(equalToConstant: 17),
            badgeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 22)
        ])
        updateStyle()
    }

    required init?(coder: NSCoder) { fatalError() }

    func setSelected(_ sel: Bool) {
        isSelected = sel
        updateStyle()
    }

    func setBadge(_ count: Int) {
        if count > 0 {
            badgeLabel.stringValue = " \(count) "
            badgeLabel.isHidden = false
        } else {
            badgeLabel.isHidden = true
        }
    }

    private func updateStyle() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if isSelected {
                layer?.backgroundColor = DSColors.navSelectedBg.cgColor
                titleLabel.textColor = DSColors.navSelectedFg
                iconLabel.textColor = DSColors.navSelectedFg
            } else if isHovered {
                layer?.backgroundColor = DSColors.navHover.cgColor
                titleLabel.textColor = DSColors.textPrimary
                iconLabel.textColor = DSColors.textSecondary
            } else {
                layer?.backgroundColor = NSColor.clear.cgColor
                titleLabel.textColor = DSColors.textPrimary
                iconLabel.textColor = DSColors.textSecondary
            }
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateStyle()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true; updateStyle() }
    override func mouseExited(with event: NSEvent) { isHovered = false; updateStyle() }
    override func mouseUp(with event: NSEvent) { onClick?(viewId) }
}

// MARK: - KPI Card

final class DSKPICard: NSView {
    private let titleLbl = NSTextField(labelWithString: "")
    private let valueLbl = NSTextField(labelWithString: "0")
    private let accent: Bool

    init(title: String, accent: Bool = false) {
        self.accent = accent
        super.init(frame: .zero)
        wantsLayer = true
        titleLbl.stringValue = title
        titleLbl.font = .systemFont(ofSize: 11, weight: .semibold)
        titleLbl.textColor = DSColors.textSecondary
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        valueLbl.font = .monospacedDigitSystemFont(ofSize: 19, weight: .bold)
        valueLbl.textColor = accent ? DSColors.accentBlue : DSColors.textPrimary
        updateKPIStyle()
        valueLbl.translatesAutoresizingMaskIntoConstraints = false

        addSubview(titleLbl)
        addSubview(valueLbl)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 66),
            titleLbl.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            titleLbl.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            valueLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 4),
            valueLbl.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            valueLbl.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    private func updateKPIStyle() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.cornerRadius = 11
            layer?.borderWidth = 1
            layer?.backgroundColor = (accent ? DSColors.cardAccentBg : DSColors.cardBg).cgColor
            layer?.borderColor = (accent ? DSColors.accentBorder : DSColors.border).cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateKPIStyle()
    }

    func setValue(_ text: String) {
        valueLbl.stringValue = text
    }
}

// MARK: - Flat Row Model for Grouped Tables

enum DSFlatRow {
    case groupHeader(groupIdx: Int, title: String, subtitle: String)
    case fileRow(groupIdx: Int, fileIdx: Int)
}

// MARK: - Main Window Controller (All 8 Native Views)


// MARK: - Native Quick Look Host Window

final class DSFlippedClipContentView: NSView {
    override var isFlipped: Bool { true }
}

final class DSWindow: NSWindow {
    weak var qlController: DupSweepMainController?

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
        return true
    }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = qlController
        panel.delegate = qlController
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = nil
        panel.delegate = nil
    }
}

final class DupSweepMainController: NSObject, NSWindowDelegate {
    let window: DSWindow
    let engine = DSScanEngine()
    let store = DSStore.shared
    let actions = DSActionsEngine.shared

    var currentViewId = "overview"
    var theme: DSTheme = .light
    var selectedScanFolders: [String] = []
    var currentScanResult: ScanResult?
    var duplicateFlatRows: [DSFlatRow] = []
    var filteredDupGroupIndices: [Int] = []
    var selectedDupGroupIdx: Int? = nil
    var onlySelectedFilter = false
    var currentHeapType = "all"
    var currentHeapPattern = ""

    var photoGroups: [DuplicateGroup] = []
    var photoFlatRows: [DSFlatRow] = []
    var selectedPhotoGroupIdx: Int? = nil

    var audioGroups: [DuplicateGroup] = []
    var audioFlatRows: [DSFlatRow] = []
    var selectedAudioGroupIdx: Int? = nil
    var activeSound: NSSound?
    var playingAudioPath: String?

    var similarFolders: [SimilarFolderPair] = []
    var selectedFolderPairIdx: Int? = nil
    var compareResult: FolderCompareResult?
    var intersectionResults: [DSIntersectionItem] = []
    var mergePreviewSummary: DSMergeSummary?
    var compareDisplayMode: Int = 0 // 0=Diff, 1=UniqueA, 2=UniqueB, 3=Identical, 4=Intersection, 5=MergePreview

    var historyRecords: [HistoryRecord] = []

    // Sidebar & containers
    let sidebarView = DSGradientSidebarView()
    let contentHost = DSThemedView(bg: DSColors.windowBg)
    let themeToggleBtn = NSButton(title: "☀️ Light Mode", target: nil, action: nil)
    var isDarkMode = true
    var previewReqId: Int = 0
    var navButtons: [String: DSBluePillNavButton] = [:]
    var viewContainers: [String: NSView] = [:]

    // Nektony Visual Screens (Merge Folders, Compare Folders, Compare Files)
    let mergeCardA = DSBigDropCard(placeholder: "Choose a folder", acceptsFiles: false)
    let mergeCardB = DSBigDropCard(placeholder: "Choose a folder", acceptsFiles: false)
    let mergeVisualPolicyPopup = NSPopUpButton()
    let mergeVisualMoveChk = NSButton(checkboxWithTitle: "Move instead of copy", target: nil, action: nil)
    let mergeVisualStatusLbl = NSTextField(labelWithString: "Drop or choose two folders above to organize and merge them cleanly.")
    let mergeReviewBtn = NSButton(title: "Review", target: nil, action: nil)

    let cmpFolderCardA = DSBigDropCard(placeholder: "Choose a folder", acceptsFiles: false)
    let cmpFolderCardB = DSBigDropCard(placeholder: "Choose a folder", acceptsFiles: false)
    let cmpFoldersActionBtn = NSButton(title: "Compare Folders", target: nil, action: nil)

    let cmpFileCardA = DSBigDropCard(placeholder: "Choose a file", acceptsFiles: true)
    let cmpFileCardB = DSBigDropCard(placeholder: "Choose a file", acceptsFiles: true)
    let cmpFilesResultCard = DSThemedView(bg: DSColors.cardBg, border: DSColors.border, radius: 11, borderWidth: 1)
    let cmpFilesVerdictLbl = NSTextField(labelWithString: "")
    let cmpFilesDetailsLbl = NSTextField(wrappingLabelWithString: "")
    let cmpFilesDiffBtn = NSButton(title: "View Line-by-Line Text Diff…", target: nil, action: nil)
    let cmpFilesActionBtn = NSButton(title: "Compare Files", target: nil, action: nil)

    // View 0: Overview (Welcome Drop-Zone + Post-Scan Dashboard)
    let ovWelcomeWrap = NSView()
    let ovStatsWrap = NSView()
    let ovDropZone = DSDropZoneView()
    let ovHeroIcon = NSImageView()
    let ovFolderNameLbl = NSTextField(labelWithString: "")
    let ovBreadcrumbLbl = NSTextField(labelWithString: "")
    let toastView = DSToastView()
    let ovSelectedChips = DSChipStripView()
    let dupSelectedChips = DSChipStripView()
    let ovClearBtn = NSButton(title: "Clear List", target: nil, action: nil)
    let ovChartToggle = NSSegmentedControl(labels: ["Pie chart", "Bar chart"], trackingMode: .selectOne, target: nil, action: nil)
    let ovKpiScanned = DSKPICard(title: "Files Scanned")
    let ovKpiGroups = DSKPICard(title: "Duplicate Groups")
    let ovKpiCopies = DSKPICard(title: "Extra Copies")
    let ovKpiWasted = DSKPICard(title: "Reclaimable Space", accent: true)
    let ovPieWrap = NSView()
    let ovDonutChart = DSDonutChartView()
    let ovLegendStack = NSStackView()
    let ovBarChart = DSBarChartView()
    let ovBtnNewScan = NSButton(title: "Change Folders", target: nil, action: nil)
    let ovBtnRescan = NSButton(title: "Rescan", target: nil, action: nil)
    let ovBtnScanNow = NSButton(title: "Find duplicates", target: nil, action: nil)
    let ovBtnReview = NSButton(title: "Review and Remove", target: nil, action: nil)

    // View 1: Duplicate Files
    let dupFilterSeg = NSSegmentedControl(labels: ["All Duplicates", "Selected Only"], trackingMode: .selectOne, target: nil, action: nil)
    let dupSaveSessBtn = NSButton(title: "Save Session", target: nil, action: nil)
    let dupExportCsvBtn = NSButton(title: "Export CSV", target: nil, action: nil)
    let dupExportJsonBtn = NSButton(title: "Export JSON", target: nil, action: nil)
    let dupCongratsBanner = DSThemedView(bg: DSColors.congratsBg, border: NSColor(hex: "#2ED17F"), radius: 9, borderWidth: 1)
    let dupCongratsLabel = NSTextField(labelWithString: "")
    let dupPathInput = NSTextField()
    let dupMinSizeField = NSTextField()
    let dupCategoryPopup = NSPopUpButton()
    let dupIncludeHiddenChk = NSButton(checkboxWithTitle: "Include hidden", target: nil, action: nil)
    let dupStartBtn = NSButton(title: "Start scanning", target: nil, action: nil)
    let dupCancelBtn = NSButton(title: "Cancel", target: nil, action: nil)
    let dupProgressBar = NSProgressIndicator()
    let dupProgressLbl = NSTextField(labelWithString: "Ready to scan.")
    let dupKpiScanned = DSKPICard(title: "Files Scanned")
    let dupKpiGroups = DSKPICard(title: "Duplicate Groups")
    let dupKpiCopies = DSKPICard(title: "Extra Copies")
    let dupKpiWasted = DSKPICard(title: "Reclaimable Space", accent: true)
    let dupRulePopup = NSPopUpButton()
    let dupHeapPopup = NSPopUpButton()
    let dupSearchField = NSSearchField()
    let dupSortPopup = NSPopUpButton()
    let dupTable = NSTableView()
    let dupPreviewImage = NSImageView()
    let dupPreviewTextScroll = NSScrollView()
    let dupPreviewTextView = NSTextView()
    let dupPreviewMeta = NSTextField(wrappingLabelWithString: "Click any file row to preview image, audio, or text and inspect full metadata.")
    let dupPreviewPlayBtn = NSButton(title: "▶ Play Audio", target: nil, action: nil)
    let dupSelectionBadge = NSTextField(labelWithString: "0 selected (0 B)")
    let dupHardlinkBtn = NSButton(title: "Hardlink", target: nil, action: nil)
    let dupMoveBtn = NSButton(title: "Move…", target: nil, action: nil)
    let dupReviewBtn = NSButton(title: "Review to Remove", target: nil, action: nil)
    let dupReviewPillBtn = DSReviewPillButton()
    let dupSmartSplitBtn = DSSplitSmartSelectButton()
    let dupSearchDrawer = DSThemedView(bg: DSColors.cardBg, border: DSColors.border, radius: 10, borderWidth: 1)
    var dupSearchDrawerHeight: NSLayoutConstraint?
    let dupLeftRangeLbl = NSTextField(labelWithString: "All duplicate groups")
    let dupEmptyStateWrap = NSView()
    let dupEmptyStatsLbl = NSTextField(labelWithString: "0 groups  |  0 files  |  0 B")
    let dupDetailWrap = NSView()
    let dupDetailHeaderLbl = NSTextField(labelWithString: "")
    let dupCopiesTable = NSTableView()

    // View 2: Similar Photos (Nektony Master-Detail)
    let photoPathField = NSTextField()
    let photoSlider = NSSlider(value: 80, minValue: 65, maxValue: 100, target: nil, action: nil)
    let photoThreshLbl = NSTextField(labelWithString: "80%")
    let photoStatusLbl = NSTextField(labelWithString: "Choose a photo folder or click Photos Library.")
    let photoTable = NSTableView()
    let photoCopiesTable = NSTableView()
    let photoSearchDrawer = DSThemedView(bg: DSColors.cardBg, border: DSColors.border, radius: 10, borderWidth: 1)
    let photoLeftRangeLbl = NSTextField(labelWithString: "Similar photo groups")
    let photoEmptyStateWrap = NSView()
    let photoEmptyStatsLbl = NSTextField(labelWithString: "0 groups  |  0 photos  |  0 B")
    let photoDetailWrap = NSView()
    let photoDetailHeaderLbl = NSTextField(labelWithString: "")
    let photoPreviewImg = NSImageView()
    let photoSelectionBadge = NSTextField(labelWithString: "0 selected (0 B)")
    let photoSmartSplitBtn = DSSplitSmartSelectButton()
    let photoReviewPillBtn = DSReviewPillButton(title: "Review to Remove", symbol: "trash")
    let photoAutoBtn = NSButton(title: "Smart Select (Keep Best)", target: nil, action: nil)
    let photoCompareBtn = NSButton(title: "Compare Side-by-Side", target: nil, action: nil)
    let photoTrashBtn = NSButton(title: "Review and Remove", target: nil, action: nil)
    let photoScanBtn = NSButton(title: "Find Similar Photos", target: nil, action: nil)
    let photoCancelBtn = NSButton(title: "Cancel", target: nil, action: nil)

    // View 3: Similar Audio (Nektony Master-Detail)
    let audioPathField = NSTextField()
    let audioSlider = NSSlider(value: 80, minValue: 60, maxValue: 100, target: nil, action: nil)
    let audioThreshLbl = NSTextField(labelWithString: "80%")
    let audioStatusLbl = NSTextField(labelWithString: "Choose a music folder to find similar audio.")
    let audioTable = NSTableView()
    let audioCopiesTable = NSTableView()
    let audioSearchDrawer = DSThemedView(bg: DSColors.cardBg, border: DSColors.border, radius: 10, borderWidth: 1)
    let audioLeftRangeLbl = NSTextField(labelWithString: "Similar audio groups")
    let audioEmptyStateWrap = NSView()
    let audioEmptyStatsLbl = NSTextField(labelWithString: "0 groups  |  0 tracks  |  0 B")
    let audioDetailWrap = NSView()
    let audioDetailHeaderLbl = NSTextField(labelWithString: "")
    let audioSelectionBadge = NSTextField(labelWithString: "0 selected (0 B)")
    let audioSmartSplitBtn = DSSplitSmartSelectButton()
    let audioReviewPillBtn = DSReviewPillButton(title: "Review to Remove", symbol: "trash")
    let audioAutoBtn = NSButton(title: "Smart Select (Keep Largest)", target: nil, action: nil)
    let audioPlayBtn = NSButton(title: "▶ Play / Stop Selected", target: nil, action: nil)
    let audioTrashBtn = NSButton(title: "Review and Remove", target: nil, action: nil)

    // View 4: Similar Folders (Nektony Master-Detail)
    let folderPathField = NSTextField()
    let folderMinSimField = NSTextField()
    let folderStatusLbl = NSTextField(labelWithString: "Choose a parent folder to analyze overlapping subfolders.")
    let folderTable = NSTableView()
    let folderSearchDrawer = DSThemedView(bg: DSColors.cardBg, border: DSColors.border, radius: 10, borderWidth: 1)
    let folderLeftRangeLbl = NSTextField(labelWithString: "Similar folder pairs")
    let folderEmptyStateWrap = NSView()
    let folderEmptyStatsLbl = NSTextField(labelWithString: "0 pairs  |  0 shared files  |  0 B")
    let folderDetailWrap = NSView()
    let folderDetailHeaderLbl = NSTextField(labelWithString: "")
    let folderDetailInfoLbl = NSTextField(wrappingLabelWithString: "")
    let folderSmartSplitBtn = DSSplitSmartSelectButton()
    let folderReviewPillBtn = DSReviewPillButton(title: "Compare & Merge", symbol: "arrow.triangle.merge")

    // View 5: Merge Folders (Two-Folder + Multi-Folder & Intersection)
    let cmpAField = NSTextField()
    let cmpBField = NSTextField()
    let mergePolicyPopup = NSPopUpButton()
    let mergeMoveChk = NSButton(checkboxWithTitle: "Move instead of copy", target: nil, action: nil)
    let multiFoldersText = NSTextView()
    let multiTargetField = NSTextField()
    let cmpModeSeg = NSSegmentedControl(labels: ["Different", "Unique A", "Unique B", "Identical", "Intersection", "Merge Plan"], trackingMode: .selectOne, target: nil, action: nil)
    let cmpStatusLbl = NSTextField(labelWithString: "Pick Folder A and Folder B to compare or merge, or use Multi-Folder tools.")
    let cmpTable = NSTableView()

    // View 6: History & Restore
    let historyStatusLbl = NSTextField(labelWithString: "No actions recorded yet.")
    let historyTable = NSTableView()

    // View 7: Preferences (4 Tabs)
    let prefTabSeg = NSSegmentedControl(labels: ["Scan & Performance", "Auto-Select & Priority", "Removal & Safety", "Protected & Exclude"], trackingMode: .selectOne, target: nil, action: nil)
    var prefPanes: [NSView] = []
    let prefMinSizeField = NSTextField()
    let prefMaxSizeField = NSTextField()
    let prefWorkersField = NSTextField()
    let prefHiddenChk = NSButton(checkboxWithTitle: "Include hidden files by default", target: nil, action: nil)
    let prefSymlinksChk = NSButton(checkboxWithTitle: "Follow symbolic links", target: nil, action: nil)
    let prefAutoRulePopup = NSPopUpButton()
    let prefPriorityChainField = NSTextField()
    let prefDeleteModePopup = NSPopUpButton()
    let prefAllowAllChk = NSButton(checkboxWithTitle: "Allow removing all copies (disable 1-copy safety guard)", target: nil, action: nil)
    let prefProtectedField = NSTextField()
    let prefExcludeField = NSTextField()

    override init() {
        let rect = NSRect(x: 0, y: 0, width: 1460, height: 900)
        window = DSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "Duplicate File Finder — DupSweep"
        window.minSize = NSSize(width: 1220, height: 760)
        window.qlController = self
        window.center()
        window.delegate = self

        let s = store.getSettings()
        isDarkMode = (s.theme != "light")
        theme = DSTheme.forName(isDarkMode ? "dark" : "light")
        NSApp.appearance = NSAppearance(named: isDarkMode ? .darkAqua : .aqua)

        buildShell()
        buildOverviewView()
        buildMergeFoldersScreen()
        buildCompareFoldersScreen()
        buildCompareFilesScreen()
        buildDuplicatesView()
        buildPhotosView()
        buildAudioView()
        buildFoldersView()
        buildCompareView()
        buildHistoryView()
        buildPreferencesView()
        buildMenuBar()

        loadInitialState()
        applyAppearance(isDark: isDarkMode, persist: false)
        switchToView("overview")
    }

    func show() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    // MARK: - Main Shell & Sidebar

    private func buildShell() {
        let root = DSThemedView(bg: DSColors.windowBg)
        window.contentView = root

        sidebarView.translatesAutoresizingMaskIntoConstraints = false

        let divider = DSThemedView(bg: DSColors.border)
        divider.translatesAutoresizingMaskIntoConstraints = false

        contentHost.translatesAutoresizingMaskIntoConstraints = false

        toastView.translatesAutoresizingMaskIntoConstraints = false
        [sidebarView, divider, contentHost, toastView].forEach { root.addSubview($0) }
        NSLayoutConstraint.activate([
            sidebarView.topAnchor.constraint(equalTo: root.topAnchor),
            sidebarView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            sidebarView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            sidebarView.widthAnchor.constraint(equalToConstant: 264),

            divider.topAnchor.constraint(equalTo: root.topAnchor),
            divider.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: sidebarView.trailingAnchor),
            divider.widthAnchor.constraint(equalToConstant: 1),

            contentHost.topAnchor.constraint(equalTo: root.topAnchor),
            contentHost.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            contentHost.leadingAnchor.constraint(equalTo: divider.trailingAnchor),
            contentHost.trailingAnchor.constraint(equalTo: root.trailingAnchor),

            toastView.centerXAnchor.constraint(equalTo: contentHost.centerXAnchor),
            toastView.bottomAnchor.constraint(equalTo: contentHost.bottomAnchor, constant: -72)
        ])

        // Nektony Blue Gradient Sidebar Navigation (4 Primary Pills + 6 Secondary Tools)
        let navStack = NSStackView()
        navStack.orientation = .vertical
        navStack.alignment = .leading
        navStack.spacing = 6
        navStack.translatesAutoresizingMaskIntoConstraints = false
        sidebarView.addSubview(navStack)

        func addNav(_ id: String, _ symbol: String, _ title: String, _ hex: String) {
            let btn = DSBluePillNavButton(viewId: id, symbol: symbol, title: title, circleHex: hex, primary: true)
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.onClick = { [weak self] vid in self?.switchToView(vid) }
            navStack.addArrangedSubview(btn)
            btn.widthAnchor.constraint(equalTo: navStack.widthAnchor).isActive = true
            navButtons[id] = btn
        }

        // All 10 Uniform Big Modern SF-Symbol Capsule Pills
        addNav("overview", "square.on.square", "Find duplicates", "#B657FF")
        addNav("merge", "arrow.triangle.merge", "Merge folders", "#586BFF")
        addNav("compare_folders", "folder", "Compare folders", "#28B8F8")
        addNav("compare_files", "doc", "Compare files", "#14C8DC")
        addNav("duplicates", "checkmark.circle", "Duplicate Results", "#268BFF")
        addNav("photos", "photo.on.rectangle.angled", "Similar Photos", "#F5515F")
        addNav("audio", "music.note", "Similar Audio", "#FFA726")
        addNav("folders", "folder.badge.gearshape", "Similar Folders", "#2ED17F")
        addNav("history", "clock.arrow.circlepath", "History & Restore", "#7E67FF")
        addNav("preferences", "slider.horizontal.3", "Preferences", "#64748B")

        // Bottom Controls: Dark/Light Mode Toggle
        themeToggleBtn.target = self
        themeToggleBtn.action = #selector(actionToggleDarkMode)
        themeToggleBtn.bezelStyle = .rounded
        themeToggleBtn.controlSize = .regular
        themeToggleBtn.translatesAutoresizingMaskIntoConstraints = false
        sidebarView.addSubview(themeToggleBtn)

        let statusLbl = NSTextField(labelWithString: "● All Features Unlocked · Offline")
        statusLbl.font = .systemFont(ofSize: 10.5, weight: .medium)
        statusLbl.textColor = NSColor(hex: "#6EF5AE")
        statusLbl.alignment = .center
        statusLbl.translatesAutoresizingMaskIntoConstraints = false
        sidebarView.addSubview(statusLbl)

        NSLayoutConstraint.activate([
            navStack.topAnchor.constraint(equalTo: sidebarView.topAnchor, constant: 18),
            navStack.leadingAnchor.constraint(equalTo: sidebarView.leadingAnchor, constant: 12),
            navStack.trailingAnchor.constraint(equalTo: sidebarView.trailingAnchor, constant: -12),

            themeToggleBtn.bottomAnchor.constraint(equalTo: statusLbl.topAnchor, constant: -8),
            themeToggleBtn.leadingAnchor.constraint(equalTo: sidebarView.leadingAnchor, constant: 14),
            themeToggleBtn.trailingAnchor.constraint(equalTo: sidebarView.trailingAnchor, constant: -14),

            statusLbl.bottomAnchor.constraint(equalTo: sidebarView.bottomAnchor, constant: -14),
            statusLbl.leadingAnchor.constraint(equalTo: sidebarView.leadingAnchor, constant: 10),
            statusLbl.trailingAnchor.constraint(equalTo: sidebarView.trailingAnchor, constant: -10)
        ])
    }

    func registerView(_ id: String) -> NSView {
        let v = DSThemedView(bg: DSColors.windowBg)
        v.isHidden = true
        v.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(v)
        NSLayoutConstraint.activate([
            v.topAnchor.constraint(equalTo: contentHost.topAnchor),
            v.bottomAnchor.constraint(equalTo: contentHost.bottomAnchor),
            v.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            v.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor)
        ])
        viewContainers[id] = v
        return v
    }

    func makeBottomBar(in parent: NSView) -> NSView {
        let bar = DSThemedView(bg: DSColors.cardBg)
        bar.translatesAutoresizingMaskIntoConstraints = false

        let line = DSThemedView(bg: DSColors.border)
        line.translatesAutoresizingMaskIntoConstraints = false

        parent.addSubview(bar)
        bar.addSubview(line)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
            bar.heightAnchor.constraint(equalToConstant: 56),

            line.topAnchor.constraint(equalTo: bar.topAnchor),
            line.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            line.heightAnchor.constraint(equalToConstant: 1)
        ])
        return bar
    }

    func makeCard() -> NSView {
        let card = DSThemedView(bg: DSColors.cardBg, border: DSColors.border, radius: 11, borderWidth: 1)
        card.translatesAutoresizingMaskIntoConstraints = false
        return card
    }

    func switchToView(_ id: String) {
        currentViewId = id
        for (k, v) in viewContainers { v.isHidden = (k != id) }
        for (k, btn) in navButtons {
            let active = (k == id) || (id == "compare_results" && k == "merge")
            btn.setSelected(active)
        }
        if id == "history" { refreshHistory() }
        if id == "preferences" { syncPreferencesUI() }
    }

    // MARK: - VIEW 0: Find Duplicates (WelcomeVC + Post-Scan OverviewVC)

    private func buildOverviewView() {
        let v = registerView("overview")
        let bottom = makeBottomBar(in: v)

        // Pre-scan Welcome Drop-Zone
        ovWelcomeWrap.translatesAutoresizingMaskIntoConstraints = false
        ovStatsWrap.translatesAutoresizingMaskIntoConstraints = false
        ovStatsWrap.isHidden = true
        v.addSubview(ovWelcomeWrap)
        v.addSubview(ovStatsWrap)

        NSLayoutConstraint.activate([
            ovWelcomeWrap.topAnchor.constraint(equalTo: v.topAnchor, constant: 24),
            ovWelcomeWrap.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 28),
            ovWelcomeWrap.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -28),
            ovWelcomeWrap.bottomAnchor.constraint(equalTo: bottom.topAnchor, constant: -20),

            ovStatsWrap.topAnchor.constraint(equalTo: v.topAnchor, constant: 20),
            ovStatsWrap.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 24),
            ovStatsWrap.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -24),
            ovStatsWrap.bottomAnchor.constraint(equalTo: bottom.topAnchor, constant: -16)
        ])

        // Welcome Screen (Matches Screenshot 1: Duplicate File Finder)
        let welTitle = NSTextField(labelWithString: "Duplicate File Finder")
        welTitle.font = .systemFont(ofSize: 24, weight: .bold)
        welTitle.textColor = DSColors.textPrimary
        welTitle.alignment = .center
        welTitle.translatesAutoresizingMaskIntoConstraints = false

        let welSub = NSTextField(labelWithString: "Find and Remove duplicate files, folders, pictures and music files.")
        welSub.font = .systemFont(ofSize: 13)
        welSub.textColor = DSColors.textSecondary
        welSub.alignment = .center
        welSub.translatesAutoresizingMaskIntoConstraints = false

        ovDropZone.translatesAutoresizingMaskIntoConstraints = false
        ovDropZone.onFoldersDropped = { [weak self] paths in
            guard let self = self else { return }
            for p in paths where !self.selectedScanFolders.contains(p) {
                self.selectedScanFolders.append(p)
            }
            self.updateSelectedFoldersUI()
        }

        [welTitle, welSub, ovDropZone].forEach { ovWelcomeWrap.addSubview($0) }
        NSLayoutConstraint.activate([
            welTitle.topAnchor.constraint(equalTo: ovWelcomeWrap.topAnchor, constant: 6),
            welTitle.centerXAnchor.constraint(equalTo: ovWelcomeWrap.centerXAnchor),

            welSub.topAnchor.constraint(equalTo: welTitle.bottomAnchor, constant: 4),
            welSub.centerXAnchor.constraint(equalTo: ovWelcomeWrap.centerXAnchor),

            ovDropZone.topAnchor.constraint(equalTo: welSub.bottomAnchor, constant: 26),
            ovDropZone.centerXAnchor.constraint(equalTo: ovWelcomeWrap.centerXAnchor),
            ovDropZone.widthAnchor.constraint(equalToConstant: 720),
            ovDropZone.bottomAnchor.constraint(lessThanOrEqualTo: ovWelcomeWrap.bottomAnchor, constant: -8),
            ovDropZone.heightAnchor.constraint(equalToConstant: 440)
        ])

        ovHeroIcon.image = NSWorkspace.shared.icon(forFile: NSHomeDirectory())
        ovHeroIcon.imageScaling = .scaleProportionallyUpOrDown
        ovHeroIcon.translatesAutoresizingMaskIntoConstraints = false

        ovFolderNameLbl.font = .systemFont(ofSize: 19, weight: .semibold)
        ovFolderNameLbl.textColor = DSColors.textPrimary
        ovFolderNameLbl.alignment = .center
        ovFolderNameLbl.lineBreakMode = .byTruncatingMiddle
        ovFolderNameLbl.translatesAutoresizingMaskIntoConstraints = false

        ovBreadcrumbLbl.font = .systemFont(ofSize: 12)
        ovBreadcrumbLbl.textColor = DSColors.textSecondary
        ovBreadcrumbLbl.alignment = .center
        ovBreadcrumbLbl.lineBreakMode = .byTruncatingMiddle
        ovBreadcrumbLbl.translatesAutoresizingMaskIntoConstraints = false

        let addBtn = NSButton(title: "📁  Add folders", target: self, action: #selector(actionAddFolder))
        addBtn.bezelStyle = .rounded
        addBtn.controlSize = .large
        addBtn.translatesAutoresizingMaskIntoConstraints = false

        ovClearBtn.target = self
        ovClearBtn.action = #selector(actionClearFolders)
        ovClearBtn.bezelStyle = .rounded
        ovClearBtn.controlSize = .large
        ovClearBtn.isHidden = true
        ovClearBtn.translatesAutoresizingMaskIntoConstraints = false

        let btnRow = NSStackView(views: [addBtn, ovClearBtn])
        btnRow.orientation = .horizontal
        btnRow.spacing = 10
        btnRow.translatesAutoresizingMaskIntoConstraints = false

        ovSelectedChips.translatesAutoresizingMaskIntoConstraints = false
        ovSelectedChips.onRemovePath = { [weak self] path in
            self?.selectedScanFolders.removeAll { $0 == path }
            self?.updateSelectedFoldersUI()
        }

        let quickRow = NSStackView()
        quickRow.orientation = .horizontal
        quickRow.spacing = 6
        quickRow.translatesAutoresizingMaskIntoConstraints = false
        for (name, sel) in [
            ("Desktop", #selector(actionQuickDesktop)),
            ("Documents", #selector(actionQuickDocuments)),
            ("Downloads", #selector(actionQuickDownloads)),
            ("Pictures", #selector(actionQuickPictures)),
            ("Music", #selector(actionQuickMusic)),
            ("Movies", #selector(actionQuickMovies))
        ] {
            let b = NSButton(title: "+ \(name)", target: self, action: sel)
            b.bezelStyle = .rounded
            b.controlSize = .small
            quickRow.addArrangedSubview(b)
        }

        let scanForLbl = NSTextField(labelWithString: "Scanning for: all duplicates and similar items.")
        scanForLbl.font = .systemFont(ofSize: 12)
        scanForLbl.textColor = DSColors.textSecondary
        scanForLbl.alignment = .center
        scanForLbl.translatesAutoresizingMaskIntoConstraints = false

        let customizeBtn = NSButton(title: "Customize…", target: self, action: #selector(actionOpenPrefs))
        customizeBtn.isBordered = false
        customizeBtn.attributedTitle = NSAttributedString(
            string: "Customize…",
            attributes: [
                .foregroundColor: NSColor(hex: "#1E88F5"),
                .font: NSFont.systemFont(ofSize: 12.5, weight: .medium)
            ]
        )
        customizeBtn.translatesAutoresizingMaskIntoConstraints = false

        [ovHeroIcon, ovFolderNameLbl, ovBreadcrumbLbl, btnRow, ovSelectedChips, quickRow, scanForLbl, customizeBtn].forEach { ovDropZone.addSubview($0) }
        NSLayoutConstraint.activate([
            ovHeroIcon.topAnchor.constraint(equalTo: ovDropZone.topAnchor, constant: 34),
            ovHeroIcon.centerXAnchor.constraint(equalTo: ovDropZone.centerXAnchor),
            ovHeroIcon.widthAnchor.constraint(equalToConstant: 96),
            ovHeroIcon.heightAnchor.constraint(equalToConstant: 96),

            ovFolderNameLbl.topAnchor.constraint(equalTo: ovHeroIcon.bottomAnchor, constant: 12),
            ovFolderNameLbl.leadingAnchor.constraint(equalTo: ovDropZone.leadingAnchor, constant: 24),
            ovFolderNameLbl.trailingAnchor.constraint(equalTo: ovDropZone.trailingAnchor, constant: -24),

            ovBreadcrumbLbl.topAnchor.constraint(equalTo: ovFolderNameLbl.bottomAnchor, constant: 4),
            ovBreadcrumbLbl.leadingAnchor.constraint(equalTo: ovDropZone.leadingAnchor, constant: 24),
            ovBreadcrumbLbl.trailingAnchor.constraint(equalTo: ovDropZone.trailingAnchor, constant: -24),

            btnRow.topAnchor.constraint(equalTo: ovBreadcrumbLbl.bottomAnchor, constant: 18),
            btnRow.centerXAnchor.constraint(equalTo: ovDropZone.centerXAnchor),

            ovSelectedChips.topAnchor.constraint(equalTo: btnRow.bottomAnchor, constant: 12),
            ovSelectedChips.leadingAnchor.constraint(equalTo: ovDropZone.leadingAnchor, constant: 24),
            ovSelectedChips.trailingAnchor.constraint(equalTo: ovDropZone.trailingAnchor, constant: -24),

            quickRow.topAnchor.constraint(equalTo: ovSelectedChips.bottomAnchor, constant: 16),
            quickRow.centerXAnchor.constraint(equalTo: ovDropZone.centerXAnchor),

            scanForLbl.topAnchor.constraint(equalTo: quickRow.bottomAnchor, constant: 20),
            scanForLbl.centerXAnchor.constraint(equalTo: ovDropZone.centerXAnchor),

            customizeBtn.topAnchor.constraint(equalTo: scanForLbl.bottomAnchor, constant: 4),
            customizeBtn.centerXAnchor.constraint(equalTo: ovDropZone.centerXAnchor)
        ])

        // Post-Scan Overview Dashboard (Duplicates by Type + Pie/Bar toggle)
        let ovHeader = NSTextField(labelWithString: "Duplicates by Type")
        ovHeader.font = .systemFont(ofSize: 22, weight: .bold)
        ovHeader.translatesAutoresizingMaskIntoConstraints = false

        let ovSub = NSTextField(labelWithString: "Summary of reclaimable space across scanned folders")
        ovSub.font = .systemFont(ofSize: 12.5)
        ovSub.textColor = DSColors.textSecondary
        ovSub.translatesAutoresizingMaskIntoConstraints = false

        ovChartToggle.selectedSegment = 0
        ovChartToggle.target = self
        ovChartToggle.action = #selector(onOverviewChartToggle)
        ovChartToggle.translatesAutoresizingMaskIntoConstraints = false

        let kpiStack = NSStackView(views: [ovKpiScanned, ovKpiGroups, ovKpiCopies, ovKpiWasted])
        kpiStack.orientation = .horizontal
        kpiStack.distribution = .fillEqually
        kpiStack.spacing = 12
        kpiStack.translatesAutoresizingMaskIntoConstraints = false

        let chartCard = makeCard()
        ovPieWrap.translatesAutoresizingMaskIntoConstraints = false
        ovDonutChart.translatesAutoresizingMaskIntoConstraints = false
        ovLegendStack.orientation = .vertical
        ovLegendStack.alignment = .leading
        ovLegendStack.spacing = 8
        ovLegendStack.translatesAutoresizingMaskIntoConstraints = false

        ovBarChart.isHidden = true
        ovBarChart.translatesAutoresizingMaskIntoConstraints = false

        let legendTitle = NSTextField(labelWithString: "Duplicates by Category")
        legendTitle.font = .systemFont(ofSize: 14, weight: .bold)
        legendTitle.translatesAutoresizingMaskIntoConstraints = false

        ovPieWrap.addSubview(ovDonutChart)
        ovPieWrap.addSubview(legendTitle)
        ovPieWrap.addSubview(ovLegendStack)
        chartCard.addSubview(ovPieWrap)
        chartCard.addSubview(ovBarChart)

        [ovHeader, ovSub, ovChartToggle, kpiStack, chartCard].forEach { ovStatsWrap.addSubview($0) }
        NSLayoutConstraint.activate([
            ovHeader.topAnchor.constraint(equalTo: ovStatsWrap.topAnchor),
            ovHeader.leadingAnchor.constraint(equalTo: ovStatsWrap.leadingAnchor),

            ovSub.topAnchor.constraint(equalTo: ovHeader.bottomAnchor, constant: 3),
            ovSub.leadingAnchor.constraint(equalTo: ovStatsWrap.leadingAnchor),

            ovChartToggle.trailingAnchor.constraint(equalTo: ovStatsWrap.trailingAnchor),
            ovChartToggle.centerYAnchor.constraint(equalTo: ovHeader.centerYAnchor),

            kpiStack.topAnchor.constraint(equalTo: ovSub.bottomAnchor, constant: 16),
            kpiStack.leadingAnchor.constraint(equalTo: ovStatsWrap.leadingAnchor),
            kpiStack.trailingAnchor.constraint(equalTo: ovStatsWrap.trailingAnchor),

            chartCard.topAnchor.constraint(equalTo: kpiStack.bottomAnchor, constant: 16),
            chartCard.leadingAnchor.constraint(equalTo: ovStatsWrap.leadingAnchor),
            chartCard.trailingAnchor.constraint(equalTo: ovStatsWrap.trailingAnchor),
            chartCard.bottomAnchor.constraint(equalTo: ovStatsWrap.bottomAnchor),

            ovPieWrap.topAnchor.constraint(equalTo: chartCard.topAnchor, constant: 18),
            ovPieWrap.leadingAnchor.constraint(equalTo: chartCard.leadingAnchor, constant: 18),
            ovPieWrap.trailingAnchor.constraint(equalTo: chartCard.trailingAnchor, constant: -18),
            ovPieWrap.bottomAnchor.constraint(equalTo: chartCard.bottomAnchor, constant: -18),

            ovDonutChart.centerYAnchor.constraint(equalTo: ovPieWrap.centerYAnchor),
            ovDonutChart.leadingAnchor.constraint(equalTo: ovPieWrap.leadingAnchor, constant: 32),
            ovDonutChart.widthAnchor.constraint(equalToConstant: 240),
            ovDonutChart.heightAnchor.constraint(equalToConstant: 240),

            legendTitle.topAnchor.constraint(equalTo: ovPieWrap.topAnchor, constant: 16),
            legendTitle.leadingAnchor.constraint(equalTo: ovDonutChart.trailingAnchor, constant: 44),

            ovLegendStack.topAnchor.constraint(equalTo: legendTitle.bottomAnchor, constant: 12),
            ovLegendStack.leadingAnchor.constraint(equalTo: legendTitle.leadingAnchor),
            ovLegendStack.trailingAnchor.constraint(equalTo: ovPieWrap.trailingAnchor, constant: -16),

            ovBarChart.topAnchor.constraint(equalTo: chartCard.topAnchor, constant: 22),
            ovBarChart.leadingAnchor.constraint(equalTo: chartCard.leadingAnchor, constant: 22),
            ovBarChart.trailingAnchor.constraint(equalTo: chartCard.trailingAnchor, constant: -22),
            ovBarChart.bottomAnchor.constraint(equalTo: chartCard.bottomAnchor, constant: -22)
        ])

        // Bottom Bar
        let loadSessBtn = NSButton(title: "Saved Sessions…", target: self, action: #selector(actionOpenSessionsModal))
        loadSessBtn.bezelStyle = .rounded
        loadSessBtn.translatesAutoresizingMaskIntoConstraints = false

        ovBtnNewScan.target = self
        ovBtnNewScan.action = #selector(actionOverviewChangeFolders)
        ovBtnNewScan.bezelStyle = .rounded
        ovBtnNewScan.isHidden = true
        ovBtnNewScan.translatesAutoresizingMaskIntoConstraints = false

        ovBtnRescan.target = self
        ovBtnRescan.action = #selector(actionStartDuplicateScan)
        ovBtnRescan.bezelStyle = .rounded
        ovBtnRescan.isHidden = true
        ovBtnRescan.translatesAutoresizingMaskIntoConstraints = false

        ovBtnScanNow.target = self
        ovBtnScanNow.action = #selector(actionStartDuplicateScan)
        ovBtnScanNow.bezelStyle = .rounded
        ovBtnScanNow.bezelColor = NSColor(hex: "#1E96EB")
        ovBtnScanNow.translatesAutoresizingMaskIntoConstraints = false

        ovBtnReview.target = self
        ovBtnReview.action = #selector(actionJumpToDuplicates)
        ovBtnReview.bezelStyle = .rounded
        ovBtnReview.bezelColor = NSColor(hex: "#1E96EB")
        ovBtnReview.isHidden = true
        ovBtnReview.translatesAutoresizingMaskIntoConstraints = false

        [loadSessBtn, ovBtnNewScan, ovBtnRescan, ovBtnScanNow, ovBtnReview].forEach { bottom.addSubview($0) }
        NSLayoutConstraint.activate([
            loadSessBtn.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 20),
            loadSessBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),

            ovBtnNewScan.leadingAnchor.constraint(equalTo: loadSessBtn.trailingAnchor, constant: 10),
            ovBtnNewScan.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),

            ovBtnScanNow.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -24),
            ovBtnScanNow.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            ovBtnScanNow.widthAnchor.constraint(greaterThanOrEqualToConstant: 170),

            ovBtnReview.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -20),
            ovBtnReview.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),

            ovBtnRescan.trailingAnchor.constraint(equalTo: ovBtnReview.leadingAnchor, constant: -10),
            ovBtnRescan.centerYAnchor.constraint(equalTo: bottom.centerYAnchor)
        ])
    }

    // MARK: - VIEW 1: All duplicates (Nektony Master-Detail Layout)

    private func buildDuplicatesView() {
        let v = registerView("duplicates")
        let bottom = makeBottomBar(in: v)

        // 1. Clean Top Header Bar (Circular Search left | "All duplicates" center | "✨ Smart Select | ▾" right)
        let headerBar = DSThemedView(bg: DSColors.windowBg)
        headerBar.translatesAutoresizingMaskIntoConstraints = false

        let searchToggleBtn = DSCircularIconButton(symbol: "magnifyingglass", tooltip: "Search, Filter & Scan Options")
        searchToggleBtn.translatesAutoresizingMaskIntoConstraints = false
        searchToggleBtn.onClick = { [weak self] in self?.actionToggleDupSearchDrawer() }

        let titleLbl = NSTextField(labelWithString: "All duplicates")
        titleLbl.font = .systemFont(ofSize: 18, weight: .semibold)
        titleLbl.textColor = DSColors.textPrimary
        titleLbl.alignment = .center
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        dupSmartSplitBtn.translatesAutoresizingMaskIntoConstraints = false
        dupSmartSplitBtn.onSmartSelect = { [weak self] in self?.actionSmartSelect() }
        dupSmartSplitBtn.onShowMenu = { [weak self] anchor in self?.showSmartSelectMenu(from: anchor) }

        let headerSep = DSThemedView(bg: DSColors.border)
        headerSep.translatesAutoresizingMaskIntoConstraints = false

        [searchToggleBtn, titleLbl, dupSmartSplitBtn, headerSep].forEach { headerBar.addSubview($0) }
        NSLayoutConstraint.activate([
            searchToggleBtn.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor, constant: 18),
            searchToggleBtn.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),

            titleLbl.centerXAnchor.constraint(equalTo: headerBar.centerXAnchor),
            titleLbl.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),

            dupSmartSplitBtn.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor, constant: -18),
            dupSmartSplitBtn.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),

            headerSep.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor),
            headerSep.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor),
            headerSep.bottomAnchor.constraint(equalTo: headerBar.bottomAnchor),
            headerSep.heightAnchor.constraint(equalToConstant: 1)
        ])

        // 2. Collapsible Search, Filter & Scan Progress Drawer (Hidden by default for ultra-clean UI; opens on 🔍 or active scan)
        dupSearchDrawer.isHidden = true
        dupSearchDrawer.translatesAutoresizingMaskIntoConstraints = false

        dupSearchField.placeholderString = "Search duplicates by name or path…"
        dupSearchField.controlSize = .small
        dupSearchField.target = self; dupSearchField.action = #selector(onDupFilterChanged)

        dupCategoryPopup.addItems(withTitles: ["All Categories", "Images", "Videos", "Audio", "Documents", "Archives", "Code", "Apps"])
        dupCategoryPopup.controlSize = .small
        dupCategoryPopup.target = self; dupCategoryPopup.action = #selector(onDupFilterChanged)

        dupFilterSeg.selectedSegment = 0
        dupFilterSeg.controlSize = .small
        dupFilterSeg.target = self; dupFilterSeg.action = #selector(onDupFilterChanged)

        dupHeapPopup.addItems(withTitles: [
            "Heap: All Groups", "Heap: Large (>= 10 MB)", "Heap: Same-Folder",
            "Heap: Older than 30d", "Heap: Media Only", "Heap: Custom Pattern…"
        ])
        dupHeapPopup.controlSize = .small
        dupHeapPopup.target = self; dupHeapPopup.action = #selector(onHeapChanged)

        let bulkFolderBtn = NSButton(title: "Bulk Select by Folder…", target: self, action: #selector(actionBulkSelectByFolder))
        bulkFolderBtn.bezelStyle = .rounded; bulkFolderBtn.controlSize = .small

        let drawerRow1 = NSStackView(views: [dupSearchField, dupCategoryPopup, dupFilterSeg, dupHeapPopup, bulkFolderBtn])
        drawerRow1.orientation = .horizontal; drawerRow1.spacing = 8; drawerRow1.translatesAutoresizingMaskIntoConstraints = false

        dupProgressBar.isIndeterminate = false
        dupProgressBar.minValue = 0; dupProgressBar.maxValue = 1
        dupProgressBar.controlSize = .small
        dupProgressBar.translatesAutoresizingMaskIntoConstraints = false

        dupProgressLbl.font = .systemFont(ofSize: 11.5)
        dupProgressLbl.textColor = DSColors.textSecondary
        dupProgressLbl.lineBreakMode = .byTruncatingMiddle
        dupProgressLbl.translatesAutoresizingMaskIntoConstraints = false

        dupStartBtn.target = self; dupStartBtn.action = #selector(actionStartDuplicateScan)
        dupStartBtn.bezelStyle = .rounded; dupStartBtn.controlSize = .small
        dupCancelBtn.target = self; dupCancelBtn.action = #selector(actionCancelScan)
        dupCancelBtn.bezelStyle = .rounded; dupCancelBtn.controlSize = .small; dupCancelBtn.isHidden = true

        // Hidden compatibility controls wired for existing actions
        dupSaveSessBtn.target = self; dupSaveSessBtn.action = #selector(actionSaveCurrentSession)
        dupExportCsvBtn.target = self; dupExportCsvBtn.action = #selector(actionExportCSV)
        dupExportJsonBtn.target = self; dupExportJsonBtn.action = #selector(actionExportJSON)
        dupMinSizeField.stringValue = "0"
        dupRulePopup.addItems(withTitles: [
            "Keep Newest", "Keep Oldest", "Keep Shortest Path", "Keep Longest Path",
            "Keep Shortest Name", "Select Duplicates in Folder…", "Clear Selection"
        ])

        let drawerRow2 = NSStackView(views: [dupProgressBar, dupProgressLbl, dupStartBtn, dupCancelBtn])
        drawerRow2.orientation = .horizontal; drawerRow2.spacing = 8; drawerRow2.translatesAutoresizingMaskIntoConstraints = false

        dupSearchDrawer.addSubview(drawerRow1)
        dupSearchDrawer.addSubview(drawerRow2)
        NSLayoutConstraint.activate([
            drawerRow1.topAnchor.constraint(equalTo: dupSearchDrawer.topAnchor, constant: 8),
            drawerRow1.leadingAnchor.constraint(equalTo: dupSearchDrawer.leadingAnchor, constant: 12),
            drawerRow1.trailingAnchor.constraint(equalTo: dupSearchDrawer.trailingAnchor, constant: -12),
            dupSearchField.widthAnchor.constraint(greaterThanOrEqualToConstant: 180),

            drawerRow2.topAnchor.constraint(equalTo: drawerRow1.bottomAnchor, constant: 8),
            drawerRow2.leadingAnchor.constraint(equalTo: dupSearchDrawer.leadingAnchor, constant: 12),
            drawerRow2.trailingAnchor.constraint(equalTo: dupSearchDrawer.trailingAnchor, constant: -12),
            drawerRow2.bottomAnchor.constraint(equalTo: dupSearchDrawer.bottomAnchor, constant: -8),
            dupProgressBar.widthAnchor.constraint(equalToConstant: 200)
        ])

        // Congrats Banner (shown after successful removal)
        dupCongratsBanner.isHidden = true
        dupCongratsBanner.translatesAutoresizingMaskIntoConstraints = false
        dupCongratsLabel.font = .systemFont(ofSize: 12.5, weight: .semibold)
        dupCongratsLabel.textColor = DSColors.congratsFg
        dupCongratsLabel.translatesAutoresizingMaskIntoConstraints = false
        let histJumpBtn = NSButton(title: "View History / Undo", target: self, action: #selector(actionJumpToHistory))
        histJumpBtn.bezelStyle = .rounded; histJumpBtn.controlSize = .small; histJumpBtn.translatesAutoresizingMaskIntoConstraints = false
        let dismissBtn = NSButton(title: "Dismiss", target: self, action: #selector(actionDismissCongrats))
        dismissBtn.bezelStyle = .rounded; dismissBtn.controlSize = .small; dismissBtn.translatesAutoresizingMaskIntoConstraints = false
        [dupCongratsLabel, histJumpBtn, dismissBtn].forEach { dupCongratsBanner.addSubview($0) }
        NSLayoutConstraint.activate([
            dupCongratsLabel.leadingAnchor.constraint(equalTo: dupCongratsBanner.leadingAnchor, constant: 12),
            dupCongratsLabel.centerYAnchor.constraint(equalTo: dupCongratsBanner.centerYAnchor),
            dismissBtn.trailingAnchor.constraint(equalTo: dupCongratsBanner.trailingAnchor, constant: -10),
            dismissBtn.centerYAnchor.constraint(equalTo: dupCongratsBanner.centerYAnchor),
            histJumpBtn.trailingAnchor.constraint(equalTo: dismissBtn.leadingAnchor, constant: -8),
            histJumpBtn.centerYAnchor.constraint(equalTo: dupCongratsBanner.centerYAnchor)
        ])

        // 3. Master-Detail Split Area (Left Group Cards Pane | 1px Divider | Right Detail/Empty Pane)
        let leftPane = DSThemedView(bg: DSColors.sidebarBg)
        leftPane.translatesAutoresizingMaskIntoConstraints = false

        let leftHeaderPill = DSThemedView(bg: DSColors.cardAccentBg, border: DSColors.border, radius: 8, borderWidth: 1)
        leftHeaderPill.translatesAutoresizingMaskIntoConstraints = false

        dupLeftRangeLbl.font = .systemFont(ofSize: 12.5, weight: .semibold)
        dupLeftRangeLbl.textColor = DSColors.textPrimary
        dupLeftRangeLbl.lineBreakMode = .byTruncatingTail
        dupLeftRangeLbl.translatesAutoresizingMaskIntoConstraints = false

        dupSortPopup.addItems(withTitles: ["Total Size", "File Size", "Copy Count", "Name"])
        dupSortPopup.isBordered = false
        dupSortPopup.controlSize = .small
        dupSortPopup.font = .systemFont(ofSize: 12, weight: .medium)
        dupSortPopup.target = self; dupSortPopup.action = #selector(onDupFilterChanged)
        dupSortPopup.translatesAutoresizingMaskIntoConstraints = false

        leftHeaderPill.addSubview(dupLeftRangeLbl)
        leftHeaderPill.addSubview(dupSortPopup)
        NSLayoutConstraint.activate([
            leftHeaderPill.heightAnchor.constraint(equalToConstant: 36),
            dupLeftRangeLbl.leadingAnchor.constraint(equalTo: leftHeaderPill.leadingAnchor, constant: 12),
            dupLeftRangeLbl.centerYAnchor.constraint(equalTo: leftHeaderPill.centerYAnchor),
            dupLeftRangeLbl.trailingAnchor.constraint(lessThanOrEqualTo: dupSortPopup.leadingAnchor, constant: -8),
            dupSortPopup.trailingAnchor.constraint(equalTo: leftHeaderPill.trailingAnchor, constant: -8),
            dupSortPopup.centerYAnchor.constraint(equalTo: leftHeaderPill.centerYAnchor)
        ])

        let groupScroll = NSScrollView()
        groupScroll.hasVerticalScroller = true
        groupScroll.autohidesScrollers = true
        groupScroll.drawsBackground = false
        groupScroll.borderType = .noBorder
        groupScroll.translatesAutoresizingMaskIntoConstraints = false

        let grpCol = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("group"))
        grpCol.title = ""
        grpCol.width = 360
        dupTable.addTableColumn(grpCol)
        dupTable.headerView = nil
        dupTable.backgroundColor = .clear
        dupTable.selectionHighlightStyle = .none
        dupTable.rowHeight = 58
        dupTable.intercellSpacing = NSSize(width: 0, height: 6)
        dupTable.dataSource = self; dupTable.delegate = self
        dupTable.tag = 1
        groupScroll.documentView = dupTable

        leftPane.addSubview(leftHeaderPill)
        leftPane.addSubview(groupScroll)
        NSLayoutConstraint.activate([
            leftHeaderPill.topAnchor.constraint(equalTo: leftPane.topAnchor, constant: 12),
            leftHeaderPill.leadingAnchor.constraint(equalTo: leftPane.leadingAnchor, constant: 12),
            leftHeaderPill.trailingAnchor.constraint(equalTo: leftPane.trailingAnchor, constant: -12),

            groupScroll.topAnchor.constraint(equalTo: leftHeaderPill.bottomAnchor, constant: 10),
            groupScroll.leadingAnchor.constraint(equalTo: leftPane.leadingAnchor, constant: 12),
            groupScroll.trailingAnchor.constraint(equalTo: leftPane.trailingAnchor, constant: -12),
            groupScroll.bottomAnchor.constraint(equalTo: leftPane.bottomAnchor, constant: -8)
        ])

        let splitLine = DSThemedView(bg: DSColors.border)
        splitLine.translatesAutoresizingMaskIntoConstraints = false

        // Right Pane Host (State A: Empty Illustration matching screenshot | State B: Selected Group Copies + Quick Look)
        let rightPane = DSThemedView(bg: DSColors.windowBg)
        rightPane.translatesAutoresizingMaskIntoConstraints = false

        // State A: Empty State (Exact match to screenshot)
        dupEmptyStateWrap.translatesAutoresizingMaskIntoConstraints = false
        let emptyIllust = DSDuplicatesEmptyIllustrationView()
        emptyIllust.translatesAutoresizingMaskIntoConstraints = false

        let emptyTitle = NSTextField(labelWithString: "Total duplicates")
        emptyTitle.font = .systemFont(ofSize: 18, weight: .bold)
        emptyTitle.textColor = DSColors.textPrimary
        emptyTitle.alignment = .center
        emptyTitle.translatesAutoresizingMaskIntoConstraints = false

        dupEmptyStatsLbl.font = .systemFont(ofSize: 13.5, weight: .regular)
        dupEmptyStatsLbl.textColor = DSColors.textSecondary
        dupEmptyStatsLbl.alignment = .center
        dupEmptyStatsLbl.translatesAutoresizingMaskIntoConstraints = false

        let chevImg = NSImageView()
        let chCfg = NSImage.SymbolConfiguration(pointSize: 18, weight: .bold)
        chevImg.image = NSImage(systemSymbolName: "chevron.backward.2", accessibilityDescription: nil)?.withSymbolConfiguration(chCfg)
        chevImg.contentTintColor = NSColor(hex: "#9EC2FF")
        chevImg.translatesAutoresizingMaskIntoConstraints = false

        let hintLbl = NSTextField(labelWithString: "Select duplicates group to remove unneeded files")
        hintLbl.font = .systemFont(ofSize: 13.5, weight: .medium)
        hintLbl.textColor = DSColors.textSecondary
        hintLbl.translatesAutoresizingMaskIntoConstraints = false

        let hintRow = NSStackView(views: [chevImg, hintLbl])
        hintRow.orientation = .horizontal; hintRow.spacing = 10; hintRow.alignment = .centerY
        hintRow.translatesAutoresizingMaskIntoConstraints = false

        [emptyIllust, emptyTitle, dupEmptyStatsLbl, hintRow].forEach { dupEmptyStateWrap.addSubview($0) }
        NSLayoutConstraint.activate([
            emptyIllust.centerXAnchor.constraint(equalTo: dupEmptyStateWrap.centerXAnchor),
            emptyIllust.centerYAnchor.constraint(equalTo: dupEmptyStateWrap.centerYAnchor, constant: -56),
            emptyIllust.widthAnchor.constraint(equalToConstant: 260),
            emptyIllust.heightAnchor.constraint(equalToConstant: 220),

            emptyTitle.topAnchor.constraint(equalTo: emptyIllust.bottomAnchor, constant: 14),
            emptyTitle.centerXAnchor.constraint(equalTo: dupEmptyStateWrap.centerXAnchor),

            dupEmptyStatsLbl.topAnchor.constraint(equalTo: emptyTitle.bottomAnchor, constant: 6),
            dupEmptyStatsLbl.centerXAnchor.constraint(equalTo: dupEmptyStateWrap.centerXAnchor),

            hintRow.topAnchor.constraint(equalTo: dupEmptyStatsLbl.bottomAnchor, constant: 34),
            hintRow.centerXAnchor.constraint(equalTo: dupEmptyStateWrap.centerXAnchor)
        ])

        // State B: Selected Group Detail (Copies Table + Fixed Zero-Overlap Quick Look & Properties)
        dupDetailWrap.isHidden = true
        dupDetailWrap.translatesAutoresizingMaskIntoConstraints = false

        dupDetailHeaderLbl.font = .systemFont(ofSize: 15, weight: .bold)
        dupDetailHeaderLbl.textColor = DSColors.textPrimary
        dupDetailHeaderLbl.lineBreakMode = .byTruncatingMiddle
        dupDetailHeaderLbl.translatesAutoresizingMaskIntoConstraints = false

        let copiesScroll = NSScrollView()
        copiesScroll.hasVerticalScroller = true
        copiesScroll.borderType = .bezelBorder
        copiesScroll.translatesAutoresizingMaskIntoConstraints = false

        let copyCols: [(String, String, CGFloat)] = [
            ("sel", "Remove", 62),
            ("name", "File Name", 190),
            ("path", "Folder", 230),
            ("date", "Modified", 115),
            ("size", "Size", 74)
        ]
        for (id, title, w) in copyCols {
            let c = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            c.title = title; c.width = w
            dupCopiesTable.addTableColumn(c)
        }
        dupCopiesTable.dataSource = self; dupCopiesTable.delegate = self
        dupCopiesTable.rowHeight = 28; dupCopiesTable.usesAlternatingRowBackgroundColors = true
        dupCopiesTable.tag = 7
        dupCopiesTable.target = self; dupCopiesTable.doubleAction = #selector(actionQuickLookSelectedDup)
        copiesScroll.documentView = dupCopiesTable

        // Quick Look & Properties Card (Zero-overlap scrollable layout)
        let previewCard = makeCard()
        let prevTitle = NSTextField(labelWithString: "Quick Look & Properties")
        prevTitle.font = .systemFont(ofSize: 13, weight: .bold)
        prevTitle.translatesAutoresizingMaskIntoConstraints = false

        dupPreviewImage.imageScaling = .scaleProportionallyUpOrDown
        dupPreviewImage.translatesAutoresizingMaskIntoConstraints = false

        dupPreviewTextScroll.hasVerticalScroller = true
        dupPreviewTextScroll.borderType = .bezelBorder
        dupPreviewTextScroll.isHidden = true
        dupPreviewTextScroll.translatesAutoresizingMaskIntoConstraints = false
        dupPreviewTextView.isEditable = false
        dupPreviewTextView.font = .monospacedSystemFont(ofSize: 10.5, weight: .regular)
        dupPreviewTextScroll.documentView = dupPreviewTextView

        dupPreviewPlayBtn.target = self; dupPreviewPlayBtn.action = #selector(actionTogglePreviewAudio)
        dupPreviewPlayBtn.bezelStyle = .rounded; dupPreviewPlayBtn.controlSize = .small
        dupPreviewPlayBtn.isHidden = true; dupPreviewPlayBtn.translatesAutoresizingMaskIntoConstraints = false

        dupPreviewMeta.font = .systemFont(ofSize: 11.5)
        dupPreviewMeta.textColor = DSColors.textSecondary
        dupPreviewMeta.translatesAutoresizingMaskIntoConstraints = false

        let qlBtn = NSButton(title: "Quick Look", target: self, action: #selector(actionQuickLookSelectedDup))
        qlBtn.bezelStyle = .rounded; qlBtn.bezelColor = NSColor(hex: "#1E96EB"); qlBtn.controlSize = .small
        let revealBtn = NSButton(title: "Reveal", target: self, action: #selector(actionRevealSelectedDup))
        revealBtn.bezelStyle = .rounded; revealBtn.controlSize = .small
        let openBtn = NSButton(title: "Open", target: self, action: #selector(actionOpenSelectedDup))
        openBtn.bezelStyle = .rounded; openBtn.controlSize = .small
        let prevBtns = NSStackView(views: [qlBtn, revealBtn, openBtn])
        prevBtns.orientation = .horizontal; prevBtns.spacing = 6; prevBtns.translatesAutoresizingMaskIntoConstraints = false

        let metaScroll = NSScrollView()
        metaScroll.hasVerticalScroller = true
        metaScroll.autohidesScrollers = true
        metaScroll.drawsBackground = false
        metaScroll.borderType = .noBorder
        metaScroll.translatesAutoresizingMaskIntoConstraints = false

        let metaDoc = DSFlippedClipContentView()
        metaDoc.translatesAutoresizingMaskIntoConstraints = false
        metaDoc.addSubview(dupPreviewMeta)
        dupPreviewMeta.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        metaScroll.documentView = metaDoc

        let prevSep = DSThemedView(bg: DSColors.border)
        prevSep.translatesAutoresizingMaskIntoConstraints = false

        let prevMediaCol = NSStackView(views: [dupPreviewImage, dupPreviewPlayBtn])
        prevMediaCol.orientation = .vertical; prevMediaCol.alignment = .centerX; prevMediaCol.spacing = 6
        prevMediaCol.translatesAutoresizingMaskIntoConstraints = false

        let prevInfoCol = NSStackView(views: [dupPreviewTextScroll, metaScroll])
        prevInfoCol.orientation = .vertical; prevInfoCol.alignment = .leading; prevInfoCol.spacing = 6
        prevInfoCol.translatesAutoresizingMaskIntoConstraints = false

        [prevTitle, prevMediaCol, prevInfoCol, prevSep, prevBtns].forEach { previewCard.addSubview($0) }
        NSLayoutConstraint.activate([
            prevTitle.topAnchor.constraint(equalTo: previewCard.topAnchor, constant: 10),
            prevTitle.leadingAnchor.constraint(equalTo: previewCard.leadingAnchor, constant: 12),

            prevMediaCol.topAnchor.constraint(equalTo: prevTitle.bottomAnchor, constant: 8),
            prevMediaCol.leadingAnchor.constraint(equalTo: previewCard.leadingAnchor, constant: 12),
            prevMediaCol.bottomAnchor.constraint(lessThanOrEqualTo: prevSep.topAnchor, constant: -8),
            prevMediaCol.widthAnchor.constraint(equalToConstant: 200),

            dupPreviewImage.widthAnchor.constraint(equalToConstant: 196),
            dupPreviewImage.heightAnchor.constraint(equalToConstant: 165),

            prevInfoCol.topAnchor.constraint(equalTo: prevTitle.bottomAnchor, constant: 8),
            prevInfoCol.leadingAnchor.constraint(equalTo: prevMediaCol.trailingAnchor, constant: 14),
            prevInfoCol.trailingAnchor.constraint(equalTo: previewCard.trailingAnchor, constant: -12),
            prevInfoCol.bottomAnchor.constraint(equalTo: prevSep.topAnchor, constant: -8),

            dupPreviewTextScroll.widthAnchor.constraint(equalTo: prevInfoCol.widthAnchor),
            dupPreviewTextScroll.heightAnchor.constraint(equalToConstant: 82),
            metaScroll.widthAnchor.constraint(equalTo: prevInfoCol.widthAnchor),

            metaDoc.widthAnchor.constraint(equalTo: metaScroll.contentView.widthAnchor),
            dupPreviewMeta.topAnchor.constraint(equalTo: metaDoc.topAnchor, constant: 2),
            dupPreviewMeta.leadingAnchor.constraint(equalTo: metaDoc.leadingAnchor),
            dupPreviewMeta.trailingAnchor.constraint(equalTo: metaDoc.trailingAnchor, constant: -4),
            dupPreviewMeta.bottomAnchor.constraint(equalTo: metaDoc.bottomAnchor, constant: -4),

            prevSep.leadingAnchor.constraint(equalTo: previewCard.leadingAnchor, constant: 12),
            prevSep.trailingAnchor.constraint(equalTo: previewCard.trailingAnchor, constant: -12),
            prevSep.bottomAnchor.constraint(equalTo: prevBtns.topAnchor, constant: -8),
            prevSep.heightAnchor.constraint(equalToConstant: 1),

            prevBtns.bottomAnchor.constraint(equalTo: previewCard.bottomAnchor, constant: -10),
            prevBtns.leadingAnchor.constraint(equalTo: previewCard.leadingAnchor, constant: 12)
        ])

        [dupDetailHeaderLbl, copiesScroll, previewCard].forEach { dupDetailWrap.addSubview($0) }
        NSLayoutConstraint.activate([
            dupDetailHeaderLbl.topAnchor.constraint(equalTo: dupDetailWrap.topAnchor, constant: 14),
            dupDetailHeaderLbl.leadingAnchor.constraint(equalTo: dupDetailWrap.leadingAnchor, constant: 16),
            dupDetailHeaderLbl.trailingAnchor.constraint(equalTo: dupDetailWrap.trailingAnchor, constant: -16),

            copiesScroll.topAnchor.constraint(equalTo: dupDetailHeaderLbl.bottomAnchor, constant: 10),
            copiesScroll.leadingAnchor.constraint(equalTo: dupDetailWrap.leadingAnchor, constant: 16),
            copiesScroll.trailingAnchor.constraint(equalTo: dupDetailWrap.trailingAnchor, constant: -16),
            copiesScroll.heightAnchor.constraint(equalToConstant: 210),

            previewCard.topAnchor.constraint(equalTo: copiesScroll.bottomAnchor, constant: 12),
            previewCard.leadingAnchor.constraint(equalTo: dupDetailWrap.leadingAnchor, constant: 16),
            previewCard.trailingAnchor.constraint(equalTo: dupDetailWrap.trailingAnchor, constant: -16),
            previewCard.bottomAnchor.constraint(equalTo: dupDetailWrap.bottomAnchor, constant: -12)
        ])

        rightPane.addSubview(dupEmptyStateWrap)
        rightPane.addSubview(dupDetailWrap)
        NSLayoutConstraint.activate([
            dupEmptyStateWrap.topAnchor.constraint(equalTo: rightPane.topAnchor),
            dupEmptyStateWrap.bottomAnchor.constraint(equalTo: rightPane.bottomAnchor),
            dupEmptyStateWrap.leadingAnchor.constraint(equalTo: rightPane.leadingAnchor),
            dupEmptyStateWrap.trailingAnchor.constraint(equalTo: rightPane.trailingAnchor),

            dupDetailWrap.topAnchor.constraint(equalTo: rightPane.topAnchor),
            dupDetailWrap.bottomAnchor.constraint(equalTo: rightPane.bottomAnchor),
            dupDetailWrap.leadingAnchor.constraint(equalTo: rightPane.leadingAnchor),
            dupDetailWrap.trailingAnchor.constraint(equalTo: rightPane.trailingAnchor)
        ])

        // Top stack above split (congrats banner + collapsible search/progress drawer)
        let bannerStack = NSStackView(views: [dupCongratsBanner, dupSearchDrawer])
        bannerStack.orientation = .vertical; bannerStack.spacing = 6
        bannerStack.setHuggingPriority(.required, for: .vertical)
        dupSearchDrawer.setContentHuggingPriority(.required, for: .vertical)
        dupSearchDrawer.heightAnchor.constraint(equalToConstant: 70).isActive = true
        bannerStack.translatesAutoresizingMaskIntoConstraints = false

        [headerBar, bannerStack, leftPane, splitLine, rightPane].forEach { v.addSubview($0) }
        NSLayoutConstraint.activate([
            headerBar.topAnchor.constraint(equalTo: v.topAnchor),
            headerBar.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            headerBar.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            headerBar.heightAnchor.constraint(equalToConstant: 60),

            bannerStack.topAnchor.constraint(equalTo: headerBar.bottomAnchor, constant: 4),
            bannerStack.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 12),
            bannerStack.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -12),
            dupCongratsBanner.heightAnchor.constraint(equalToConstant: 36),
            dupCongratsBanner.widthAnchor.constraint(equalTo: bannerStack.widthAnchor),
            dupSearchDrawer.widthAnchor.constraint(equalTo: bannerStack.widthAnchor),

            leftPane.topAnchor.constraint(equalTo: bannerStack.bottomAnchor, constant: 4),
            leftPane.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            leftPane.bottomAnchor.constraint(equalTo: bottom.topAnchor),
            leftPane.widthAnchor.constraint(equalToConstant: 390),

            splitLine.topAnchor.constraint(equalTo: bannerStack.bottomAnchor, constant: 4),
            splitLine.leadingAnchor.constraint(equalTo: leftPane.trailingAnchor),
            splitLine.bottomAnchor.constraint(equalTo: bottom.topAnchor),
            splitLine.widthAnchor.constraint(equalToConstant: 1),

            rightPane.topAnchor.constraint(equalTo: bannerStack.bottomAnchor, constant: 4),
            rightPane.leadingAnchor.constraint(equalTo: splitLine.trailingAnchor),
            rightPane.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            rightPane.bottomAnchor.constraint(equalTo: bottom.topAnchor)
        ])

        // 4. Bottom Action Bar (Selection badge + Hardlink + Move on left | Modern "🗑 Review to Remove" pill on right)
        dupSelectionBadge.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
        dupSelectionBadge.textColor = DSColors.textSecondary
        dupSelectionBadge.translatesAutoresizingMaskIntoConstraints = false

        dupHardlinkBtn.target = self; dupHardlinkBtn.action = #selector(actionHardLinkDups)
        dupHardlinkBtn.bezelStyle = .rounded; dupHardlinkBtn.controlSize = .small; dupHardlinkBtn.isEnabled = false
        dupHardlinkBtn.translatesAutoresizingMaskIntoConstraints = false

        dupMoveBtn.target = self; dupMoveBtn.action = #selector(actionMoveDups)
        dupMoveBtn.bezelStyle = .rounded; dupMoveBtn.controlSize = .small; dupMoveBtn.isEnabled = false
        dupMoveBtn.translatesAutoresizingMaskIntoConstraints = false

        dupReviewPillBtn.translatesAutoresizingMaskIntoConstraints = false
        dupReviewPillBtn.onClick = { [weak self] in self?.actionReviewAndRemoveDups() }

        [dupSelectionBadge, dupHardlinkBtn, dupMoveBtn, dupReviewPillBtn].forEach { bottom.addSubview($0) }
        NSLayoutConstraint.activate([
            dupSelectionBadge.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 20),
            dupSelectionBadge.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),

            dupHardlinkBtn.leadingAnchor.constraint(equalTo: dupSelectionBadge.trailingAnchor, constant: 14),
            dupHardlinkBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),

            dupMoveBtn.leadingAnchor.constraint(equalTo: dupHardlinkBtn.trailingAnchor, constant: 8),
            dupMoveBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),

            dupReviewPillBtn.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -20),
            dupReviewPillBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor)
        ])
    }

    // MARK: - VIEW 2: Similar Photos (Nektony Master-Detail Layout)

    private func buildPhotosView() {
        let v = registerView("photos")
        let bottom = makeBottomBar(in: v)

        let headerBar = DSThemedView(bg: DSColors.windowBg)
        headerBar.translatesAutoresizingMaskIntoConstraints = false

        let searchToggleBtn = DSCircularIconButton(symbol: "magnifyingglass", tooltip: "Toggle Photo Scan Bar")
        searchToggleBtn.translatesAutoresizingMaskIntoConstraints = false
        searchToggleBtn.onClick = { [weak self] in self?.photoSearchDrawer.isHidden.toggle() }

        let titleLbl = NSTextField(labelWithString: "Similar Photos")
        titleLbl.font = .systemFont(ofSize: 18, weight: .semibold)
        titleLbl.textColor = DSColors.textPrimary
        titleLbl.alignment = .center
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        photoSmartSplitBtn.translatesAutoresizingMaskIntoConstraints = false
        photoSmartSplitBtn.onSmartSelect = { [weak self] in self?.actionPhotoSmartSelect() }
        photoSmartSplitBtn.onShowMenu = { [weak self] anchor in self?.showPhotoSmartMenu(from: anchor) }

        let headerSep = DSThemedView(bg: DSColors.border)
        headerSep.translatesAutoresizingMaskIntoConstraints = false
        [searchToggleBtn, titleLbl, photoSmartSplitBtn, headerSep].forEach { headerBar.addSubview($0) }
        NSLayoutConstraint.activate([
            searchToggleBtn.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor, constant: 18),
            searchToggleBtn.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            titleLbl.centerXAnchor.constraint(equalTo: headerBar.centerXAnchor),
            titleLbl.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            photoSmartSplitBtn.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor, constant: -18),
            photoSmartSplitBtn.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            headerSep.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor),
            headerSep.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor),
            headerSep.bottomAnchor.constraint(equalTo: headerBar.bottomAnchor),
            headerSep.heightAnchor.constraint(equalToConstant: 1)
        ])

        // Collapsible Scan Bar (visible initially until scan finishes)
        photoSearchDrawer.translatesAutoresizingMaskIntoConstraints = false
        photoPathField.placeholderString = "Photo folder path (e.g. ~/Pictures)"
        let browseBtn = NSButton(title: "Add folder…", target: self, action: #selector(actionPickPhotoFolder))
        browseBtn.bezelStyle = .rounded; browseBtn.controlSize = .small
        let libBtn = NSButton(title: "Photos Library", target: self, action: #selector(actionDetectPhotosLibrary))
        libBtn.bezelStyle = .rounded; libBtn.controlSize = .small
        let simTitle = NSTextField(labelWithString: "Similarity:")
        simTitle.font = .systemFont(ofSize: 11.5)
        photoSlider.target = self; photoSlider.action = #selector(onPhotoSliderChanged)
        photoSlider.widthAnchor.constraint(equalToConstant: 96).isActive = true
        photoThreshLbl.font = .monospacedDigitSystemFont(ofSize: 12, weight: .bold)
        photoScanBtn.target = self; photoScanBtn.action = #selector(actionScanSimilarPhotos)
        photoScanBtn.bezelStyle = .rounded; photoScanBtn.bezelColor = NSColor(hex: "#1E88F5"); photoScanBtn.controlSize = .small
        photoCancelBtn.target = self; photoCancelBtn.action = #selector(actionCancelScan)
        photoCancelBtn.bezelStyle = .rounded; photoCancelBtn.controlSize = .small; photoCancelBtn.isHidden = true

        let pRow = NSStackView(views: [photoPathField, browseBtn, libBtn, simTitle, photoSlider, photoThreshLbl, photoScanBtn, photoCancelBtn])
        pRow.orientation = .horizontal; pRow.spacing = 8; pRow.translatesAutoresizingMaskIntoConstraints = false
        photoStatusLbl.font = .systemFont(ofSize: 11.5); photoStatusLbl.textColor = DSColors.textSecondary; photoStatusLbl.translatesAutoresizingMaskIntoConstraints = false
        photoSearchDrawer.addSubview(pRow); photoSearchDrawer.addSubview(photoStatusLbl)
        NSLayoutConstraint.activate([
            pRow.topAnchor.constraint(equalTo: photoSearchDrawer.topAnchor, constant: 8),
            pRow.leadingAnchor.constraint(equalTo: photoSearchDrawer.leadingAnchor, constant: 12),
            pRow.trailingAnchor.constraint(equalTo: photoSearchDrawer.trailingAnchor, constant: -12),
            photoStatusLbl.topAnchor.constraint(equalTo: pRow.bottomAnchor, constant: 6),
            photoStatusLbl.leadingAnchor.constraint(equalTo: photoSearchDrawer.leadingAnchor, constant: 12),
            photoStatusLbl.bottomAnchor.constraint(equalTo: photoSearchDrawer.bottomAnchor, constant: -8)
        ])

        // Left Master Pane (Rounded Photo Group Cards)
        let leftPane = DSThemedView(bg: DSColors.sidebarBg)
        leftPane.translatesAutoresizingMaskIntoConstraints = false

        let leftHeaderPill = DSThemedView(bg: DSColors.cardAccentBg, border: DSColors.border, radius: 8, borderWidth: 1)
        leftHeaderPill.translatesAutoresizingMaskIntoConstraints = false
        photoLeftRangeLbl.font = .systemFont(ofSize: 12.5, weight: .semibold)
        photoLeftRangeLbl.textColor = DSColors.textPrimary
        photoLeftRangeLbl.translatesAutoresizingMaskIntoConstraints = false
        let pSortTag = NSTextField(labelWithString: "Total Size")
        pSortTag.font = .systemFont(ofSize: 12, weight: .medium)
        pSortTag.textColor = DSColors.textSecondary
        pSortTag.translatesAutoresizingMaskIntoConstraints = false
        leftHeaderPill.addSubview(photoLeftRangeLbl); leftHeaderPill.addSubview(pSortTag)
        NSLayoutConstraint.activate([
            leftHeaderPill.heightAnchor.constraint(equalToConstant: 36),
            photoLeftRangeLbl.leadingAnchor.constraint(equalTo: leftHeaderPill.leadingAnchor, constant: 12),
            photoLeftRangeLbl.centerYAnchor.constraint(equalTo: leftHeaderPill.centerYAnchor),
            pSortTag.trailingAnchor.constraint(equalTo: leftHeaderPill.trailingAnchor, constant: -12),
            pSortTag.centerYAnchor.constraint(equalTo: leftHeaderPill.centerYAnchor)
        ])

        let groupScroll = NSScrollView()
        groupScroll.hasVerticalScroller = true; groupScroll.autohidesScrollers = true
        groupScroll.drawsBackground = false; groupScroll.borderType = .noBorder
        groupScroll.translatesAutoresizingMaskIntoConstraints = false
        let pCol = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("group"))
        pCol.title = ""; pCol.width = 360
        photoTable.addTableColumn(pCol)
        photoTable.headerView = nil; photoTable.backgroundColor = .clear; photoTable.selectionHighlightStyle = .none
        photoTable.rowHeight = 58; photoTable.intercellSpacing = NSSize(width: 0, height: 6)
        photoTable.dataSource = self; photoTable.delegate = self; photoTable.tag = 2
        groupScroll.documentView = photoTable

        leftPane.addSubview(leftHeaderPill); leftPane.addSubview(groupScroll)
        NSLayoutConstraint.activate([
            leftHeaderPill.topAnchor.constraint(equalTo: leftPane.topAnchor, constant: 12),
            leftHeaderPill.leadingAnchor.constraint(equalTo: leftPane.leadingAnchor, constant: 12),
            leftHeaderPill.trailingAnchor.constraint(equalTo: leftPane.trailingAnchor, constant: -12),
            groupScroll.topAnchor.constraint(equalTo: leftHeaderPill.bottomAnchor, constant: 10),
            groupScroll.leadingAnchor.constraint(equalTo: leftPane.leadingAnchor, constant: 12),
            groupScroll.trailingAnchor.constraint(equalTo: leftPane.trailingAnchor, constant: -12),
            groupScroll.bottomAnchor.constraint(equalTo: leftPane.bottomAnchor, constant: -8)
        ])

        let splitLine = DSThemedView(bg: DSColors.border)
        splitLine.translatesAutoresizingMaskIntoConstraints = false

        // Right Detail Pane (Empty State matching screenshot OR Selected Photo Group Copies + Preview)
        let rightPane = DSThemedView(bg: DSColors.windowBg)
        rightPane.translatesAutoresizingMaskIntoConstraints = false

        photoEmptyStateWrap.translatesAutoresizingMaskIntoConstraints = false
        let pIllust = DSDuplicatesEmptyIllustrationView()
        pIllust.translatesAutoresizingMaskIntoConstraints = false
        let pEmptyTitle = NSTextField(labelWithString: "Total similar photos")
        pEmptyTitle.font = .systemFont(ofSize: 18, weight: .bold); pEmptyTitle.textColor = DSColors.textPrimary; pEmptyTitle.alignment = .center
        pEmptyTitle.translatesAutoresizingMaskIntoConstraints = false
        photoEmptyStatsLbl.font = .systemFont(ofSize: 13.5); photoEmptyStatsLbl.textColor = DSColors.textSecondary; photoEmptyStatsLbl.alignment = .center
        photoEmptyStatsLbl.translatesAutoresizingMaskIntoConstraints = false
        let pChev = NSImageView()
        pChev.image = NSImage(systemSymbolName: "chevron.backward.2", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 18, weight: .bold))
        pChev.contentTintColor = NSColor(hex: "#9EC2FF")
        let pHint = NSTextField(labelWithString: "Select a photo group to compare and remove unneeded shots")
        pHint.font = .systemFont(ofSize: 13.5, weight: .medium); pHint.textColor = DSColors.textSecondary
        let pHintRow = NSStackView(views: [pChev, pHint])
        pHintRow.orientation = .horizontal; pHintRow.spacing = 10; pHintRow.alignment = .centerY; pHintRow.translatesAutoresizingMaskIntoConstraints = false
        [pIllust, pEmptyTitle, photoEmptyStatsLbl, pHintRow].forEach { photoEmptyStateWrap.addSubview($0) }
        NSLayoutConstraint.activate([
            pIllust.centerXAnchor.constraint(equalTo: photoEmptyStateWrap.centerXAnchor),
            pIllust.centerYAnchor.constraint(equalTo: photoEmptyStateWrap.centerYAnchor, constant: -56),
            pIllust.widthAnchor.constraint(equalToConstant: 260), pIllust.heightAnchor.constraint(equalToConstant: 220),
            pEmptyTitle.topAnchor.constraint(equalTo: pIllust.bottomAnchor, constant: 14),
            pEmptyTitle.centerXAnchor.constraint(equalTo: photoEmptyStateWrap.centerXAnchor),
            photoEmptyStatsLbl.topAnchor.constraint(equalTo: pEmptyTitle.bottomAnchor, constant: 6),
            photoEmptyStatsLbl.centerXAnchor.constraint(equalTo: photoEmptyStateWrap.centerXAnchor),
            pHintRow.topAnchor.constraint(equalTo: photoEmptyStatsLbl.bottomAnchor, constant: 34),
            pHintRow.centerXAnchor.constraint(equalTo: photoEmptyStateWrap.centerXAnchor)
        ])

        photoDetailWrap.isHidden = true
        photoDetailWrap.translatesAutoresizingMaskIntoConstraints = false
        photoDetailHeaderLbl.font = .systemFont(ofSize: 15, weight: .bold)
        photoDetailHeaderLbl.textColor = DSColors.textPrimary
        photoDetailHeaderLbl.translatesAutoresizingMaskIntoConstraints = false

        let pCopiesScroll = NSScrollView()
        pCopiesScroll.hasVerticalScroller = true; pCopiesScroll.borderType = .bezelBorder; pCopiesScroll.translatesAutoresizingMaskIntoConstraints = false
        for (id, t, w) in [("sel", "Remove", 58), ("thumb", "Photo", 56), ("name", "File Name", 190), ("sim", "Match", 62), ("dims", "Resolution", 92), ("size", "Size", 76), ("path", "Folder", 190)] {
            let c = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id)); c.title = t; c.width = CGFloat(w)
            photoCopiesTable.addTableColumn(c)
        }
        photoCopiesTable.dataSource = self; photoCopiesTable.delegate = self; photoCopiesTable.rowHeight = 46; photoCopiesTable.tag = 8
        photoCopiesTable.target = self; photoCopiesTable.doubleAction = #selector(actionOpenPhotoCompare)
        pCopiesScroll.documentView = photoCopiesTable

        let pPrevCard = makeCard()
        photoPreviewImg.imageScaling = .scaleProportionallyUpOrDown
        photoPreviewImg.translatesAutoresizingMaskIntoConstraints = false
        pPrevCard.addSubview(photoPreviewImg)
        NSLayoutConstraint.activate([
            photoPreviewImg.topAnchor.constraint(equalTo: pPrevCard.topAnchor, constant: 12),
            photoPreviewImg.bottomAnchor.constraint(equalTo: pPrevCard.bottomAnchor, constant: -12),
            photoPreviewImg.leadingAnchor.constraint(equalTo: pPrevCard.leadingAnchor, constant: 12),
            photoPreviewImg.trailingAnchor.constraint(equalTo: pPrevCard.trailingAnchor, constant: -12)
        ])

        [photoDetailHeaderLbl, pCopiesScroll, pPrevCard].forEach { photoDetailWrap.addSubview($0) }
        NSLayoutConstraint.activate([
            photoDetailHeaderLbl.topAnchor.constraint(equalTo: photoDetailWrap.topAnchor, constant: 14),
            photoDetailHeaderLbl.leadingAnchor.constraint(equalTo: photoDetailWrap.leadingAnchor, constant: 16),
            photoDetailHeaderLbl.trailingAnchor.constraint(equalTo: photoDetailWrap.trailingAnchor, constant: -16),
            pCopiesScroll.topAnchor.constraint(equalTo: photoDetailHeaderLbl.bottomAnchor, constant: 10),
            pCopiesScroll.leadingAnchor.constraint(equalTo: photoDetailWrap.leadingAnchor, constant: 16),
            pCopiesScroll.trailingAnchor.constraint(equalTo: photoDetailWrap.trailingAnchor, constant: -16),
            pCopiesScroll.heightAnchor.constraint(equalToConstant: 230),
            pPrevCard.topAnchor.constraint(equalTo: pCopiesScroll.bottomAnchor, constant: 12),
            pPrevCard.leadingAnchor.constraint(equalTo: photoDetailWrap.leadingAnchor, constant: 16),
            pPrevCard.trailingAnchor.constraint(equalTo: photoDetailWrap.trailingAnchor, constant: -16),
            pPrevCard.bottomAnchor.constraint(equalTo: photoDetailWrap.bottomAnchor, constant: -12)
        ])

        rightPane.addSubview(photoEmptyStateWrap); rightPane.addSubview(photoDetailWrap)
        NSLayoutConstraint.activate([
            photoEmptyStateWrap.topAnchor.constraint(equalTo: rightPane.topAnchor), photoEmptyStateWrap.bottomAnchor.constraint(equalTo: rightPane.bottomAnchor),
            photoEmptyStateWrap.leadingAnchor.constraint(equalTo: rightPane.leadingAnchor), photoEmptyStateWrap.trailingAnchor.constraint(equalTo: rightPane.trailingAnchor),
            photoDetailWrap.topAnchor.constraint(equalTo: rightPane.topAnchor), photoDetailWrap.bottomAnchor.constraint(equalTo: rightPane.bottomAnchor),
            photoDetailWrap.leadingAnchor.constraint(equalTo: rightPane.leadingAnchor), photoDetailWrap.trailingAnchor.constraint(equalTo: rightPane.trailingAnchor)
        ])

        let pBannerStack = NSStackView(views: [photoSearchDrawer])
        pBannerStack.orientation = .vertical
        pBannerStack.setHuggingPriority(.required, for: .vertical)
        photoSearchDrawer.setContentHuggingPriority(.required, for: .vertical)
        photoSearchDrawer.heightAnchor.constraint(equalToConstant: 64).isActive = true
        pBannerStack.translatesAutoresizingMaskIntoConstraints = false

        [headerBar, pBannerStack, leftPane, splitLine, rightPane].forEach { v.addSubview($0) }
        NSLayoutConstraint.activate([
            headerBar.topAnchor.constraint(equalTo: v.topAnchor),
            headerBar.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            headerBar.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            headerBar.heightAnchor.constraint(equalToConstant: 60),

            pBannerStack.topAnchor.constraint(equalTo: headerBar.bottomAnchor, constant: 4),
            pBannerStack.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 12),
            pBannerStack.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -12),
            photoSearchDrawer.widthAnchor.constraint(equalTo: pBannerStack.widthAnchor),

            leftPane.topAnchor.constraint(equalTo: pBannerStack.bottomAnchor, constant: 4),
            leftPane.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            leftPane.bottomAnchor.constraint(equalTo: bottom.topAnchor),
            leftPane.widthAnchor.constraint(equalToConstant: 390),

            splitLine.topAnchor.constraint(equalTo: pBannerStack.bottomAnchor, constant: 4),
            splitLine.leadingAnchor.constraint(equalTo: leftPane.trailingAnchor),
            splitLine.bottomAnchor.constraint(equalTo: bottom.topAnchor),
            splitLine.widthAnchor.constraint(equalToConstant: 1),

            rightPane.topAnchor.constraint(equalTo: pBannerStack.bottomAnchor, constant: 4),
            rightPane.leadingAnchor.constraint(equalTo: splitLine.trailingAnchor),
            rightPane.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            rightPane.bottomAnchor.constraint(equalTo: bottom.topAnchor)
        ])

        photoSelectionBadge.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
        photoSelectionBadge.textColor = DSColors.textSecondary
        photoSelectionBadge.translatesAutoresizingMaskIntoConstraints = false
        photoCompareBtn.target = self; photoCompareBtn.action = #selector(actionOpenPhotoCompare)
        photoCompareBtn.bezelStyle = .rounded; photoCompareBtn.controlSize = .small; photoCompareBtn.isEnabled = false
        photoCompareBtn.translatesAutoresizingMaskIntoConstraints = false
        photoReviewPillBtn.translatesAutoresizingMaskIntoConstraints = false
        photoReviewPillBtn.onClick = { [weak self] in self?.actionReviewRemovePhotos() }

        [photoSelectionBadge, photoCompareBtn, photoReviewPillBtn].forEach { bottom.addSubview($0) }
        NSLayoutConstraint.activate([
            photoSelectionBadge.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 20),
            photoSelectionBadge.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            photoCompareBtn.leadingAnchor.constraint(equalTo: photoSelectionBadge.trailingAnchor, constant: 14),
            photoCompareBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            photoReviewPillBtn.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -20),
            photoReviewPillBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor)
        ])
    }

    // MARK: - VIEW 3: Similar Audio (Nektony Master-Detail Layout)

    private func buildAudioView() {
        let v = registerView("audio")
        let bottom = makeBottomBar(in: v)

        let headerBar = DSThemedView(bg: DSColors.windowBg)
        headerBar.translatesAutoresizingMaskIntoConstraints = false

        let searchToggleBtn = DSCircularIconButton(symbol: "magnifyingglass", tooltip: "Toggle Audio Scan Bar")
        searchToggleBtn.translatesAutoresizingMaskIntoConstraints = false
        searchToggleBtn.onClick = { [weak self] in self?.audioSearchDrawer.isHidden.toggle() }

        let titleLbl = NSTextField(labelWithString: "Similar Audio")
        titleLbl.font = .systemFont(ofSize: 18, weight: .semibold)
        titleLbl.textColor = DSColors.textPrimary
        titleLbl.alignment = .center
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        audioSmartSplitBtn.translatesAutoresizingMaskIntoConstraints = false
        audioSmartSplitBtn.onSmartSelect = { [weak self] in self?.actionAudioSmartSelect() }
        audioSmartSplitBtn.onShowMenu = { [weak self] anchor in self?.showAudioSmartMenu(from: anchor) }

        let headerSep = DSThemedView(bg: DSColors.border)
        headerSep.translatesAutoresizingMaskIntoConstraints = false
        [searchToggleBtn, titleLbl, audioSmartSplitBtn, headerSep].forEach { headerBar.addSubview($0) }
        NSLayoutConstraint.activate([
            searchToggleBtn.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor, constant: 18),
            searchToggleBtn.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            titleLbl.centerXAnchor.constraint(equalTo: headerBar.centerXAnchor),
            titleLbl.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            audioSmartSplitBtn.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor, constant: -18),
            audioSmartSplitBtn.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            headerSep.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor),
            headerSep.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor),
            headerSep.bottomAnchor.constraint(equalTo: headerBar.bottomAnchor),
            headerSep.heightAnchor.constraint(equalToConstant: 1)
        ])

        audioSearchDrawer.translatesAutoresizingMaskIntoConstraints = false
        audioPathField.placeholderString = "Music folder path (e.g. ~/Music)"
        let browseBtn = NSButton(title: "Add folder…", target: self, action: #selector(actionPickAudioFolder))
        browseBtn.bezelStyle = .rounded; browseBtn.controlSize = .small
        let simTitle = NSTextField(labelWithString: "Similarity:")
        simTitle.font = .systemFont(ofSize: 11.5)
        audioSlider.target = self; audioSlider.action = #selector(onAudioSliderChanged)
        audioSlider.widthAnchor.constraint(equalToConstant: 96).isActive = true
        audioThreshLbl.font = .monospacedDigitSystemFont(ofSize: 12, weight: .bold)
        let scanBtn = NSButton(title: "Find Similar Audio", target: self, action: #selector(actionScanSimilarAudio))
        scanBtn.bezelStyle = .rounded; scanBtn.bezelColor = NSColor(hex: "#1E88F5"); scanBtn.controlSize = .small

        let aRow = NSStackView(views: [audioPathField, browseBtn, simTitle, audioSlider, audioThreshLbl, scanBtn])
        aRow.orientation = .horizontal; aRow.spacing = 8; aRow.translatesAutoresizingMaskIntoConstraints = false
        audioStatusLbl.font = .systemFont(ofSize: 11.5); audioStatusLbl.textColor = DSColors.textSecondary; audioStatusLbl.translatesAutoresizingMaskIntoConstraints = false
        audioSearchDrawer.addSubview(aRow); audioSearchDrawer.addSubview(audioStatusLbl)
        NSLayoutConstraint.activate([
            aRow.topAnchor.constraint(equalTo: audioSearchDrawer.topAnchor, constant: 8),
            aRow.leadingAnchor.constraint(equalTo: audioSearchDrawer.leadingAnchor, constant: 12),
            aRow.trailingAnchor.constraint(equalTo: audioSearchDrawer.trailingAnchor, constant: -12),
            audioStatusLbl.topAnchor.constraint(equalTo: aRow.bottomAnchor, constant: 6),
            audioStatusLbl.leadingAnchor.constraint(equalTo: audioSearchDrawer.leadingAnchor, constant: 12),
            audioStatusLbl.bottomAnchor.constraint(equalTo: audioSearchDrawer.bottomAnchor, constant: -8)
        ])

        // Left Master Pane
        let leftPane = DSThemedView(bg: DSColors.sidebarBg)
        leftPane.translatesAutoresizingMaskIntoConstraints = false

        let leftHeaderPill = DSThemedView(bg: DSColors.cardAccentBg, border: DSColors.border, radius: 8, borderWidth: 1)
        leftHeaderPill.translatesAutoresizingMaskIntoConstraints = false
        audioLeftRangeLbl.font = .systemFont(ofSize: 12.5, weight: .semibold)
        audioLeftRangeLbl.textColor = DSColors.textPrimary
        audioLeftRangeLbl.translatesAutoresizingMaskIntoConstraints = false
        let aSortTag = NSTextField(labelWithString: "Total Size")
        aSortTag.font = .systemFont(ofSize: 12, weight: .medium); aSortTag.textColor = DSColors.textSecondary
        aSortTag.translatesAutoresizingMaskIntoConstraints = false
        leftHeaderPill.addSubview(audioLeftRangeLbl); leftHeaderPill.addSubview(aSortTag)
        NSLayoutConstraint.activate([
            leftHeaderPill.heightAnchor.constraint(equalToConstant: 36),
            audioLeftRangeLbl.leadingAnchor.constraint(equalTo: leftHeaderPill.leadingAnchor, constant: 12),
            audioLeftRangeLbl.centerYAnchor.constraint(equalTo: leftHeaderPill.centerYAnchor),
            aSortTag.trailingAnchor.constraint(equalTo: leftHeaderPill.trailingAnchor, constant: -12),
            aSortTag.centerYAnchor.constraint(equalTo: leftHeaderPill.centerYAnchor)
        ])

        let groupScroll = NSScrollView()
        groupScroll.hasVerticalScroller = true; groupScroll.autohidesScrollers = true
        groupScroll.drawsBackground = false; groupScroll.borderType = .noBorder
        groupScroll.translatesAutoresizingMaskIntoConstraints = false
        let aCol = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("group"))
        aCol.title = ""; aCol.width = 360
        audioTable.addTableColumn(aCol)
        audioTable.headerView = nil; audioTable.backgroundColor = .clear; audioTable.selectionHighlightStyle = .none
        audioTable.rowHeight = 58; audioTable.intercellSpacing = NSSize(width: 0, height: 6)
        audioTable.dataSource = self; audioTable.delegate = self; audioTable.tag = 3
        groupScroll.documentView = audioTable

        leftPane.addSubview(leftHeaderPill); leftPane.addSubview(groupScroll)
        NSLayoutConstraint.activate([
            leftHeaderPill.topAnchor.constraint(equalTo: leftPane.topAnchor, constant: 12),
            leftHeaderPill.leadingAnchor.constraint(equalTo: leftPane.leadingAnchor, constant: 12),
            leftHeaderPill.trailingAnchor.constraint(equalTo: leftPane.trailingAnchor, constant: -12),
            groupScroll.topAnchor.constraint(equalTo: leftHeaderPill.bottomAnchor, constant: 10),
            groupScroll.leadingAnchor.constraint(equalTo: leftPane.leadingAnchor, constant: 12),
            groupScroll.trailingAnchor.constraint(equalTo: leftPane.trailingAnchor, constant: -12),
            groupScroll.bottomAnchor.constraint(equalTo: leftPane.bottomAnchor, constant: -8)
        ])

        let splitLine = DSThemedView(bg: DSColors.border)
        splitLine.translatesAutoresizingMaskIntoConstraints = false

        // Right Detail Pane
        let rightPane = DSThemedView(bg: DSColors.windowBg)
        rightPane.translatesAutoresizingMaskIntoConstraints = false

        audioEmptyStateWrap.translatesAutoresizingMaskIntoConstraints = false
        let aIllust = DSDuplicatesEmptyIllustrationView()
        aIllust.translatesAutoresizingMaskIntoConstraints = false
        let aEmptyTitle = NSTextField(labelWithString: "Total similar audio")
        aEmptyTitle.font = .systemFont(ofSize: 18, weight: .bold); aEmptyTitle.textColor = DSColors.textPrimary; aEmptyTitle.alignment = .center
        aEmptyTitle.translatesAutoresizingMaskIntoConstraints = false
        audioEmptyStatsLbl.font = .systemFont(ofSize: 13.5); audioEmptyStatsLbl.textColor = DSColors.textSecondary; audioEmptyStatsLbl.alignment = .center
        audioEmptyStatsLbl.translatesAutoresizingMaskIntoConstraints = false
        let aChev = NSImageView()
        aChev.image = NSImage(systemSymbolName: "chevron.backward.2", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 18, weight: .bold))
        aChev.contentTintColor = NSColor(hex: "#9EC2FF")
        let aHint = NSTextField(labelWithString: "Select an audio group to listen and remove duplicate tracks")
        aHint.font = .systemFont(ofSize: 13.5, weight: .medium); aHint.textColor = DSColors.textSecondary
        let aHintRow = NSStackView(views: [aChev, aHint])
        aHintRow.orientation = .horizontal; aHintRow.spacing = 10; aHintRow.alignment = .centerY; aHintRow.translatesAutoresizingMaskIntoConstraints = false
        [aIllust, aEmptyTitle, audioEmptyStatsLbl, aHintRow].forEach { audioEmptyStateWrap.addSubview($0) }
        NSLayoutConstraint.activate([
            aIllust.centerXAnchor.constraint(equalTo: audioEmptyStateWrap.centerXAnchor),
            aIllust.centerYAnchor.constraint(equalTo: audioEmptyStateWrap.centerYAnchor, constant: -56),
            aIllust.widthAnchor.constraint(equalToConstant: 260), aIllust.heightAnchor.constraint(equalToConstant: 220),
            aEmptyTitle.topAnchor.constraint(equalTo: aIllust.bottomAnchor, constant: 14),
            aEmptyTitle.centerXAnchor.constraint(equalTo: audioEmptyStateWrap.centerXAnchor),
            audioEmptyStatsLbl.topAnchor.constraint(equalTo: aEmptyTitle.bottomAnchor, constant: 6),
            audioEmptyStatsLbl.centerXAnchor.constraint(equalTo: audioEmptyStateWrap.centerXAnchor),
            aHintRow.topAnchor.constraint(equalTo: audioEmptyStatsLbl.bottomAnchor, constant: 34),
            aHintRow.centerXAnchor.constraint(equalTo: audioEmptyStateWrap.centerXAnchor)
        ])

        audioDetailWrap.isHidden = true
        audioDetailWrap.translatesAutoresizingMaskIntoConstraints = false
        audioDetailHeaderLbl.font = .systemFont(ofSize: 15, weight: .bold)
        audioDetailHeaderLbl.textColor = DSColors.textPrimary
        audioDetailHeaderLbl.translatesAutoresizingMaskIntoConstraints = false

        let aCopiesScroll = NSScrollView()
        aCopiesScroll.hasVerticalScroller = true; aCopiesScroll.borderType = .bezelBorder; aCopiesScroll.translatesAutoresizingMaskIntoConstraints = false
        for (id, t, w) in [("sel", "Remove", 58), ("name", "Audio File", 240), ("sim", "Match", 65), ("size", "Size", 80), ("path", "Folder", 240)] {
            let c = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id)); c.title = t; c.width = CGFloat(w)
            audioCopiesTable.addTableColumn(c)
        }
        audioCopiesTable.dataSource = self; audioCopiesTable.delegate = self; audioCopiesTable.rowHeight = 28; audioCopiesTable.tag = 9
        audioCopiesTable.target = self; audioCopiesTable.doubleAction = #selector(actionToggleSelectedAudio)
        aCopiesScroll.documentView = audioCopiesTable

        [audioDetailHeaderLbl, aCopiesScroll].forEach { audioDetailWrap.addSubview($0) }
        NSLayoutConstraint.activate([
            audioDetailHeaderLbl.topAnchor.constraint(equalTo: audioDetailWrap.topAnchor, constant: 14),
            audioDetailHeaderLbl.leadingAnchor.constraint(equalTo: audioDetailWrap.leadingAnchor, constant: 16),
            audioDetailHeaderLbl.trailingAnchor.constraint(equalTo: audioDetailWrap.trailingAnchor, constant: -16),
            aCopiesScroll.topAnchor.constraint(equalTo: audioDetailHeaderLbl.bottomAnchor, constant: 10),
            aCopiesScroll.leadingAnchor.constraint(equalTo: audioDetailWrap.leadingAnchor, constant: 16),
            aCopiesScroll.trailingAnchor.constraint(equalTo: audioDetailWrap.trailingAnchor, constant: -16),
            aCopiesScroll.bottomAnchor.constraint(equalTo: audioDetailWrap.bottomAnchor, constant: -12)
        ])

        rightPane.addSubview(audioEmptyStateWrap); rightPane.addSubview(audioDetailWrap)
        NSLayoutConstraint.activate([
            audioEmptyStateWrap.topAnchor.constraint(equalTo: rightPane.topAnchor), audioEmptyStateWrap.bottomAnchor.constraint(equalTo: rightPane.bottomAnchor),
            audioEmptyStateWrap.leadingAnchor.constraint(equalTo: rightPane.leadingAnchor), audioEmptyStateWrap.trailingAnchor.constraint(equalTo: rightPane.trailingAnchor),
            audioDetailWrap.topAnchor.constraint(equalTo: rightPane.topAnchor), audioDetailWrap.bottomAnchor.constraint(equalTo: rightPane.bottomAnchor),
            audioDetailWrap.leadingAnchor.constraint(equalTo: rightPane.leadingAnchor), audioDetailWrap.trailingAnchor.constraint(equalTo: rightPane.trailingAnchor)
        ])

        let aBannerStack = NSStackView(views: [audioSearchDrawer])
        aBannerStack.orientation = .vertical
        aBannerStack.setHuggingPriority(.required, for: .vertical)
        audioSearchDrawer.setContentHuggingPriority(.required, for: .vertical)
        audioSearchDrawer.heightAnchor.constraint(equalToConstant: 64).isActive = true
        aBannerStack.translatesAutoresizingMaskIntoConstraints = false

        [headerBar, aBannerStack, leftPane, splitLine, rightPane].forEach { v.addSubview($0) }
        NSLayoutConstraint.activate([
            headerBar.topAnchor.constraint(equalTo: v.topAnchor),
            headerBar.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            headerBar.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            headerBar.heightAnchor.constraint(equalToConstant: 60),

            aBannerStack.topAnchor.constraint(equalTo: headerBar.bottomAnchor, constant: 4),
            aBannerStack.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 12),
            aBannerStack.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -12),
            audioSearchDrawer.widthAnchor.constraint(equalTo: aBannerStack.widthAnchor),

            leftPane.topAnchor.constraint(equalTo: aBannerStack.bottomAnchor, constant: 4),
            leftPane.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            leftPane.bottomAnchor.constraint(equalTo: bottom.topAnchor),
            leftPane.widthAnchor.constraint(equalToConstant: 390),

            splitLine.topAnchor.constraint(equalTo: aBannerStack.bottomAnchor, constant: 4),
            splitLine.leadingAnchor.constraint(equalTo: leftPane.trailingAnchor),
            splitLine.bottomAnchor.constraint(equalTo: bottom.topAnchor),
            splitLine.widthAnchor.constraint(equalToConstant: 1),

            rightPane.topAnchor.constraint(equalTo: aBannerStack.bottomAnchor, constant: 4),
            rightPane.leadingAnchor.constraint(equalTo: splitLine.trailingAnchor),
            rightPane.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            rightPane.bottomAnchor.constraint(equalTo: bottom.topAnchor)
        ])

        audioSelectionBadge.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
        audioSelectionBadge.textColor = DSColors.textSecondary
        audioSelectionBadge.translatesAutoresizingMaskIntoConstraints = false
        audioPlayBtn.target = self; audioPlayBtn.action = #selector(actionToggleSelectedAudio)
        audioPlayBtn.bezelStyle = .rounded; audioPlayBtn.controlSize = .small; audioPlayBtn.isEnabled = false
        audioPlayBtn.translatesAutoresizingMaskIntoConstraints = false
        audioReviewPillBtn.translatesAutoresizingMaskIntoConstraints = false
        audioReviewPillBtn.onClick = { [weak self] in self?.actionReviewRemoveAudio() }

        [audioSelectionBadge, audioPlayBtn, audioReviewPillBtn].forEach { bottom.addSubview($0) }
        NSLayoutConstraint.activate([
            audioSelectionBadge.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 20),
            audioSelectionBadge.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            audioPlayBtn.leadingAnchor.constraint(equalTo: audioSelectionBadge.trailingAnchor, constant: 14),
            audioPlayBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            audioReviewPillBtn.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -20),
            audioReviewPillBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor)
        ])
    }
}
