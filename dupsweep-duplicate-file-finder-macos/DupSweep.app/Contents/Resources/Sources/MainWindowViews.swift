import Foundation
import AppKit
import QuickLookUI

// MARK: - Views 4–7: Similar Folders, Merge Folders, History & Restore, 4-Tab Preferences

extension DupSweepMainController {

    // MARK: - VIEW 4: Similar Folders (Nektony Master-Detail Layout)

    func buildFoldersView() {
        let v = registerView("folders")
        let bottom = makeBottomBar(in: v)

        let headerBar = DSThemedView(bg: DSColors.windowBg)
        headerBar.translatesAutoresizingMaskIntoConstraints = false

        let searchToggleBtn = DSCircularIconButton(symbol: "magnifyingglass", tooltip: "Toggle Folder Scan Bar")
        searchToggleBtn.translatesAutoresizingMaskIntoConstraints = false
        searchToggleBtn.onClick = { [weak self] in self?.folderSearchDrawer.isHidden.toggle() }

        let titleLbl = NSTextField(labelWithString: "Similar Folders")
        titleLbl.font = .systemFont(ofSize: 18, weight: .semibold)
        titleLbl.textColor = DSColors.textPrimary
        titleLbl.alignment = .center
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        folderSmartSplitBtn.translatesAutoresizingMaskIntoConstraints = false
        folderSmartSplitBtn.onSmartSelect = { [weak self] in self?.actionCompareSelectedFolderPair() }
        folderSmartSplitBtn.onShowMenu = { [weak self] anchor in self?.showFolderSmartMenu(from: anchor) }

        let headerSep = DSThemedView(bg: DSColors.border)
        headerSep.translatesAutoresizingMaskIntoConstraints = false
        [searchToggleBtn, titleLbl, folderSmartSplitBtn, headerSep].forEach { headerBar.addSubview($0) }
        NSLayoutConstraint.activate([
            searchToggleBtn.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor, constant: 18),
            searchToggleBtn.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            titleLbl.centerXAnchor.constraint(equalTo: headerBar.centerXAnchor),
            titleLbl.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            folderSmartSplitBtn.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor, constant: -18),
            folderSmartSplitBtn.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            headerSep.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor),
            headerSep.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor),
            headerSep.bottomAnchor.constraint(equalTo: headerBar.bottomAnchor),
            headerSep.heightAnchor.constraint(equalToConstant: 1)
        ])

        folderSearchDrawer.translatesAutoresizingMaskIntoConstraints = false
        folderPathField.placeholderString = "Parent folder path (e.g. ~/Documents)"
        let browseBtn = NSButton(title: "Add folder…", target: self, action: #selector(actionPickFolderScan))
        browseBtn.bezelStyle = .rounded; browseBtn.controlSize = .small
        let minLbl = NSTextField(labelWithString: "Min Overlap (%):")
        minLbl.font = .systemFont(ofSize: 11.5)
        folderMinSimField.stringValue = "50"
        folderMinSimField.controlSize = .small
        folderMinSimField.widthAnchor.constraint(equalToConstant: 56).isActive = true
        let scanBtn = NSButton(title: "Analyze Folders", target: self, action: #selector(actionScanSimilarFolders))
        scanBtn.bezelStyle = .rounded; scanBtn.bezelColor = NSColor(hex: "#1E88F5"); scanBtn.controlSize = .small

        let fRow = NSStackView(views: [folderPathField, browseBtn, minLbl, folderMinSimField, scanBtn])
        fRow.orientation = .horizontal; fRow.spacing = 8; fRow.translatesAutoresizingMaskIntoConstraints = false
        folderStatusLbl.font = .systemFont(ofSize: 11.5); folderStatusLbl.textColor = DSColors.textSecondary; folderStatusLbl.translatesAutoresizingMaskIntoConstraints = false
        folderSearchDrawer.addSubview(fRow); folderSearchDrawer.addSubview(folderStatusLbl)
        NSLayoutConstraint.activate([
            fRow.topAnchor.constraint(equalTo: folderSearchDrawer.topAnchor, constant: 8),
            fRow.leadingAnchor.constraint(equalTo: folderSearchDrawer.leadingAnchor, constant: 12),
            fRow.trailingAnchor.constraint(equalTo: folderSearchDrawer.trailingAnchor, constant: -12),
            folderStatusLbl.topAnchor.constraint(equalTo: fRow.bottomAnchor, constant: 6),
            folderStatusLbl.leadingAnchor.constraint(equalTo: folderSearchDrawer.leadingAnchor, constant: 12),
            folderStatusLbl.bottomAnchor.constraint(equalTo: folderSearchDrawer.bottomAnchor, constant: -8)
        ])

        // Left Master Pane (Rounded Similar Folder Pair Cards)
        let leftPane = DSThemedView(bg: DSColors.sidebarBg)
        leftPane.translatesAutoresizingMaskIntoConstraints = false

        let leftHeaderPill = DSThemedView(bg: DSColors.cardAccentBg, border: DSColors.border, radius: 8, borderWidth: 1)
        leftHeaderPill.translatesAutoresizingMaskIntoConstraints = false
        folderLeftRangeLbl.font = .systemFont(ofSize: 12.5, weight: .semibold)
        folderLeftRangeLbl.textColor = DSColors.textPrimary
        folderLeftRangeLbl.translatesAutoresizingMaskIntoConstraints = false
        let fSortTag = NSTextField(labelWithString: "Overlap %")
        fSortTag.font = .systemFont(ofSize: 12, weight: .medium); fSortTag.textColor = DSColors.textSecondary
        fSortTag.translatesAutoresizingMaskIntoConstraints = false
        leftHeaderPill.addSubview(folderLeftRangeLbl); leftHeaderPill.addSubview(fSortTag)
        NSLayoutConstraint.activate([
            leftHeaderPill.heightAnchor.constraint(equalToConstant: 36),
            folderLeftRangeLbl.leadingAnchor.constraint(equalTo: leftHeaderPill.leadingAnchor, constant: 12),
            folderLeftRangeLbl.centerYAnchor.constraint(equalTo: leftHeaderPill.centerYAnchor),
            fSortTag.trailingAnchor.constraint(equalTo: leftHeaderPill.trailingAnchor, constant: -12),
            fSortTag.centerYAnchor.constraint(equalTo: leftHeaderPill.centerYAnchor)
        ])

        let groupScroll = NSScrollView()
        groupScroll.hasVerticalScroller = true; groupScroll.autohidesScrollers = true
        groupScroll.drawsBackground = false; groupScroll.borderType = .noBorder
        groupScroll.translatesAutoresizingMaskIntoConstraints = false
        let fCol = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("pair"))
        fCol.title = ""; fCol.width = 360
        folderTable.addTableColumn(fCol)
        folderTable.headerView = nil; folderTable.backgroundColor = .clear; folderTable.selectionHighlightStyle = .none
        folderTable.rowHeight = 62; folderTable.intercellSpacing = NSSize(width: 0, height: 6)
        folderTable.dataSource = self; folderTable.delegate = self; folderTable.tag = 4
        groupScroll.documentView = folderTable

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

        // Right Detail Pane (Empty State matching screenshot OR Selected Folder Pair Details)
        let rightPane = DSThemedView(bg: DSColors.windowBg)
        rightPane.translatesAutoresizingMaskIntoConstraints = false

        folderEmptyStateWrap.translatesAutoresizingMaskIntoConstraints = false
        let fIllust = DSDuplicatesEmptyIllustrationView()
        fIllust.translatesAutoresizingMaskIntoConstraints = false
        let fEmptyTitle = NSTextField(labelWithString: "Total similar folders")
        fEmptyTitle.font = .systemFont(ofSize: 18, weight: .bold); fEmptyTitle.textColor = DSColors.textPrimary; fEmptyTitle.alignment = .center
        fEmptyTitle.translatesAutoresizingMaskIntoConstraints = false
        folderEmptyStatsLbl.font = .systemFont(ofSize: 13.5); folderEmptyStatsLbl.textColor = DSColors.textSecondary; folderEmptyStatsLbl.alignment = .center
        folderEmptyStatsLbl.translatesAutoresizingMaskIntoConstraints = false
        let fChev = NSImageView()
        fChev.image = NSImage(systemSymbolName: "chevron.backward.2", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 18, weight: .bold))
        fChev.contentTintColor = NSColor(hex: "#9EC2FF")
        let fHint = NSTextField(labelWithString: "Select a folder pair to compare, merge or remove duplicate folder")
        fHint.font = .systemFont(ofSize: 13.5, weight: .medium); fHint.textColor = DSColors.textSecondary
        let fHintRow = NSStackView(views: [fChev, fHint])
        fHintRow.orientation = .horizontal; fHintRow.spacing = 10; fHintRow.alignment = .centerY; fHintRow.translatesAutoresizingMaskIntoConstraints = false
        [fIllust, fEmptyTitle, folderEmptyStatsLbl, fHintRow].forEach { folderEmptyStateWrap.addSubview($0) }
        NSLayoutConstraint.activate([
            fIllust.centerXAnchor.constraint(equalTo: folderEmptyStateWrap.centerXAnchor),
            fIllust.centerYAnchor.constraint(equalTo: folderEmptyStateWrap.centerYAnchor, constant: -56),
            fIllust.widthAnchor.constraint(equalToConstant: 260), fIllust.heightAnchor.constraint(equalToConstant: 220),
            fEmptyTitle.topAnchor.constraint(equalTo: fIllust.bottomAnchor, constant: 14),
            fEmptyTitle.centerXAnchor.constraint(equalTo: folderEmptyStateWrap.centerXAnchor),
            folderEmptyStatsLbl.topAnchor.constraint(equalTo: fEmptyTitle.bottomAnchor, constant: 6),
            folderEmptyStatsLbl.centerXAnchor.constraint(equalTo: folderEmptyStateWrap.centerXAnchor),
            fHintRow.topAnchor.constraint(equalTo: folderEmptyStatsLbl.bottomAnchor, constant: 34),
            fHintRow.centerXAnchor.constraint(equalTo: folderEmptyStateWrap.centerXAnchor)
        ])

        folderDetailWrap.isHidden = true
        folderDetailWrap.translatesAutoresizingMaskIntoConstraints = false
        let detailCard = makeCard()
        folderDetailHeaderLbl.font = .systemFont(ofSize: 17, weight: .bold)
        folderDetailHeaderLbl.textColor = DSColors.textPrimary
        folderDetailHeaderLbl.translatesAutoresizingMaskIntoConstraints = false

        folderDetailInfoLbl.font = .monospacedSystemFont(ofSize: 12.5, weight: .regular)
        folderDetailInfoLbl.textColor = DSColors.textSecondary
        folderDetailInfoLbl.translatesAutoresizingMaskIntoConstraints = false

        let cmpPairBtn = NSButton(title: "Compare & Merge Folders", target: self, action: #selector(actionCompareSelectedFolderPair))
        cmpPairBtn.bezelStyle = .rounded; cmpPairBtn.bezelColor = NSColor(hex: "#1E88F5")
        let tABtn = NSButton(title: "Trash Folder A", target: self, action: #selector(actionTrashSelectedFolderA))
        tABtn.bezelStyle = .rounded; tABtn.bezelColor = NSColor(hex: "#F54B4B")
        let tBBtn = NSButton(title: "Trash Folder B", target: self, action: #selector(actionTrashSelectedFolderB))
        tBBtn.bezelStyle = .rounded; tBBtn.bezelColor = NSColor(hex: "#F54B4B")
        let actRow = NSStackView(views: [cmpPairBtn, tABtn, tBBtn])
        actRow.orientation = .horizontal; actRow.spacing = 10; actRow.translatesAutoresizingMaskIntoConstraints = false

        [folderDetailHeaderLbl, folderDetailInfoLbl, actRow].forEach { detailCard.addSubview($0) }
        NSLayoutConstraint.activate([
            folderDetailHeaderLbl.topAnchor.constraint(equalTo: detailCard.topAnchor, constant: 20),
            folderDetailHeaderLbl.leadingAnchor.constraint(equalTo: detailCard.leadingAnchor, constant: 20),
            folderDetailHeaderLbl.trailingAnchor.constraint(equalTo: detailCard.trailingAnchor, constant: -20),

            folderDetailInfoLbl.topAnchor.constraint(equalTo: folderDetailHeaderLbl.bottomAnchor, constant: 14),
            folderDetailInfoLbl.leadingAnchor.constraint(equalTo: detailCard.leadingAnchor, constant: 20),
            folderDetailInfoLbl.trailingAnchor.constraint(equalTo: detailCard.trailingAnchor, constant: -20),

            actRow.topAnchor.constraint(equalTo: folderDetailInfoLbl.bottomAnchor, constant: 24),
            actRow.leadingAnchor.constraint(equalTo: detailCard.leadingAnchor, constant: 20),
            actRow.bottomAnchor.constraint(equalTo: detailCard.bottomAnchor, constant: -20)
        ])

        folderDetailWrap.addSubview(detailCard)
        NSLayoutConstraint.activate([
            detailCard.topAnchor.constraint(equalTo: folderDetailWrap.topAnchor, constant: 24),
            detailCard.leadingAnchor.constraint(equalTo: folderDetailWrap.leadingAnchor, constant: 24),
            detailCard.trailingAnchor.constraint(equalTo: folderDetailWrap.trailingAnchor, constant: -24)
        ])

        rightPane.addSubview(folderEmptyStateWrap); rightPane.addSubview(folderDetailWrap)
        NSLayoutConstraint.activate([
            folderEmptyStateWrap.topAnchor.constraint(equalTo: rightPane.topAnchor), folderEmptyStateWrap.bottomAnchor.constraint(equalTo: rightPane.bottomAnchor),
            folderEmptyStateWrap.leadingAnchor.constraint(equalTo: rightPane.leadingAnchor), folderEmptyStateWrap.trailingAnchor.constraint(equalTo: rightPane.trailingAnchor),
            folderDetailWrap.topAnchor.constraint(equalTo: rightPane.topAnchor), folderDetailWrap.bottomAnchor.constraint(equalTo: rightPane.bottomAnchor),
            folderDetailWrap.leadingAnchor.constraint(equalTo: rightPane.leadingAnchor), folderDetailWrap.trailingAnchor.constraint(equalTo: rightPane.trailingAnchor)
        ])

        let fBannerStack = NSStackView(views: [folderSearchDrawer])
        fBannerStack.orientation = .vertical
        fBannerStack.setHuggingPriority(.required, for: .vertical)
        folderSearchDrawer.setContentHuggingPriority(.required, for: .vertical)
        folderSearchDrawer.heightAnchor.constraint(equalToConstant: 64).isActive = true
        fBannerStack.translatesAutoresizingMaskIntoConstraints = false

        [headerBar, fBannerStack, leftPane, splitLine, rightPane].forEach { v.addSubview($0) }
        NSLayoutConstraint.activate([
            headerBar.topAnchor.constraint(equalTo: v.topAnchor),
            headerBar.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            headerBar.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            headerBar.heightAnchor.constraint(equalToConstant: 60),

            fBannerStack.topAnchor.constraint(equalTo: headerBar.bottomAnchor, constant: 4),
            fBannerStack.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 12),
            fBannerStack.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -12),
            folderSearchDrawer.widthAnchor.constraint(equalTo: fBannerStack.widthAnchor),

            leftPane.topAnchor.constraint(equalTo: fBannerStack.bottomAnchor, constant: 4),
            leftPane.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            leftPane.bottomAnchor.constraint(equalTo: bottom.topAnchor),
            leftPane.widthAnchor.constraint(equalToConstant: 390),

            splitLine.topAnchor.constraint(equalTo: fBannerStack.bottomAnchor, constant: 4),
            splitLine.leadingAnchor.constraint(equalTo: leftPane.trailingAnchor),
            splitLine.bottomAnchor.constraint(equalTo: bottom.topAnchor),
            splitLine.widthAnchor.constraint(equalToConstant: 1),

            rightPane.topAnchor.constraint(equalTo: fBannerStack.bottomAnchor, constant: 4),
            rightPane.leadingAnchor.constraint(equalTo: splitLine.trailingAnchor),
            rightPane.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            rightPane.bottomAnchor.constraint(equalTo: bottom.topAnchor)
        ])

        let trashABtn = NSButton(title: "Trash Folder A", target: self, action: #selector(actionTrashSelectedFolderA))
        trashABtn.bezelStyle = .rounded; trashABtn.controlSize = .small; trashABtn.translatesAutoresizingMaskIntoConstraints = false
        let trashBBtn = NSButton(title: "Trash Folder B", target: self, action: #selector(actionTrashSelectedFolderB))
        trashBBtn.bezelStyle = .rounded; trashBBtn.controlSize = .small; trashBBtn.translatesAutoresizingMaskIntoConstraints = false
        folderReviewPillBtn.translatesAutoresizingMaskIntoConstraints = false
        folderReviewPillBtn.onClick = { [weak self] in self?.actionCompareSelectedFolderPair() }

        [trashABtn, trashBBtn, folderReviewPillBtn].forEach { bottom.addSubview($0) }
        NSLayoutConstraint.activate([
            trashABtn.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 20),
            trashABtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            trashBBtn.leadingAnchor.constraint(equalTo: trashABtn.trailingAnchor, constant: 8),
            trashBBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            folderReviewPillBtn.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -20),
            folderReviewPillBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor)
        ])
    }

    // MARK: - VIEW 5: Merge Folders (Two-Folder Compare/Diff/Merge + Multi-Folder Merge & Intersection)

    func buildCompareView() {
        let v = registerView("compare_results")
        let bottom = makeBottomBar(in: v)

        let titleLbl = NSTextField(labelWithString: "Merge Folders")
        titleLbl.font = .systemFont(ofSize: 20, weight: .bold); titleLbl.translatesAutoresizingMaskIntoConstraints = false
        let subLbl = NSTextField(labelWithString: "Compare two folders, view line-by-line diffs, find intersections, or merge multiple folders without duplicates")
        subLbl.font = .systemFont(ofSize: 12); subLbl.textColor = DSColors.textSecondary; subLbl.translatesAutoresizingMaskIntoConstraints = false

        // Card 1: Two-Folder Compare & Merge
        let card1 = makeCard()
        cmpAField.placeholderString = "Folder A (Source)"
        let btnA = NSButton(title: "Browse A…", target: self, action: #selector(actionPickCompareA))
        btnA.bezelStyle = .rounded; btnA.controlSize = .small
        cmpBField.placeholderString = "Folder B (Target)"
        let btnB = NSButton(title: "Browse B…", target: self, action: #selector(actionPickCompareB))
        btnB.bezelStyle = .rounded; btnB.controlSize = .small
        let cmpBtn = NSButton(title: "Compare", target: self, action: #selector(actionRunCompare))
        cmpBtn.bezelStyle = .rounded; cmpBtn.bezelColor = NSColor(hex: "#1E96EB"); cmpBtn.controlSize = .small

        let r1 = NSStackView(views: [cmpAField, btnA, cmpBField, btnB, cmpBtn])
        r1.orientation = .horizontal; r1.spacing = 6; r1.translatesAutoresizingMaskIntoConstraints = false

        let polLbl = NSTextField(labelWithString: "Conflict Policy:")
        polLbl.font = .systemFont(ofSize: 11.5)
        mergePolicyPopup.addItems(withTitles: ["Keep Newest", "Keep Largest", "Skip Existing", "Rename Conflicts"])
        mergePolicyPopup.controlSize = .small
        mergeMoveChk.controlSize = .small
        let dryBtn = NSButton(title: "Preview Merge (Dry Run)", target: self, action: #selector(actionDryMergeTwo))
        dryBtn.bezelStyle = .rounded; dryBtn.controlSize = .small
        let runBtn = NSButton(title: "Review and Merge", target: self, action: #selector(actionRunMergeTwo))
        runBtn.bezelStyle = .rounded; runBtn.bezelColor = NSColor(hex: "#1E96EB"); runBtn.controlSize = .small

        let r2 = NSStackView(views: [polLbl, mergePolicyPopup, mergeMoveChk, dryBtn, runBtn])
        r2.orientation = .horizontal; r2.spacing = 8; r2.translatesAutoresizingMaskIntoConstraints = false

        card1.addSubview(r1); card1.addSubview(r2)
        NSLayoutConstraint.activate([
            r1.topAnchor.constraint(equalTo: card1.topAnchor, constant: 10),
            r1.leadingAnchor.constraint(equalTo: card1.leadingAnchor, constant: 12),
            r1.trailingAnchor.constraint(equalTo: card1.trailingAnchor, constant: -12),
            r2.topAnchor.constraint(equalTo: r1.bottomAnchor, constant: 8),
            r2.leadingAnchor.constraint(equalTo: card1.leadingAnchor, constant: 12),
            r2.trailingAnchor.constraint(lessThanOrEqualTo: card1.trailingAnchor, constant: -12),
            r2.bottomAnchor.constraint(equalTo: card1.bottomAnchor, constant: -10)
        ])

        // Card 2: Multi-Folder Merge & Folder Intersection
        let card2 = makeCard()
        let mTitle = NSTextField(labelWithString: "Multi-Folder Merge & Folder Intersection")
        mTitle.font = .systemFont(ofSize: 12.5, weight: .bold); mTitle.translatesAutoresizingMaskIntoConstraints = false
        let addSrcBtn = NSButton(title: "+ Add Source Folder…", target: self, action: #selector(actionAddMultiSource))
        addSrcBtn.bezelStyle = .rounded; addSrcBtn.controlSize = .small; addSrcBtn.translatesAutoresizingMaskIntoConstraints = false

        let multiScroll = NSScrollView()
        multiScroll.hasVerticalScroller = true; multiScroll.borderType = .bezelBorder; multiScroll.translatesAutoresizingMaskIntoConstraints = false
        multiFoldersText.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        multiFoldersText.string = ""
        multiScroll.documentView = multiFoldersText

        multiTargetField.placeholderString = "Master Target Folder (for Multi-Folder Merge)"
        let btnTarget = NSButton(title: "Browse Target…", target: self, action: #selector(actionPickMultiTarget))
        btnTarget.bezelStyle = .rounded; btnTarget.controlSize = .small
        let interBtn = NSButton(title: "Find Intersection", target: self, action: #selector(actionRunIntersection))
        interBtn.bezelStyle = .rounded; interBtn.controlSize = .small
        let mDryBtn = NSButton(title: "Preview Multi-Merge", target: self, action: #selector(actionDryMultiMerge))
        mDryBtn.bezelStyle = .rounded; mDryBtn.controlSize = .small
        let mRunBtn = NSButton(title: "Review and Merge All", target: self, action: #selector(actionRunMultiMerge))
        mRunBtn.bezelStyle = .rounded; mRunBtn.bezelColor = NSColor(hex: "#1E96EB"); mRunBtn.controlSize = .small

        let mr = NSStackView(views: [multiTargetField, btnTarget, interBtn, mDryBtn, mRunBtn])
        mr.orientation = .horizontal; mr.spacing = 6; mr.translatesAutoresizingMaskIntoConstraints = false

        [mTitle, addSrcBtn, multiScroll, mr].forEach { card2.addSubview($0) }
        NSLayoutConstraint.activate([
            mTitle.topAnchor.constraint(equalTo: card2.topAnchor, constant: 8),
            mTitle.leadingAnchor.constraint(equalTo: card2.leadingAnchor, constant: 12),
            addSrcBtn.centerYAnchor.constraint(equalTo: mTitle.centerYAnchor),
            addSrcBtn.trailingAnchor.constraint(equalTo: card2.trailingAnchor, constant: -12),

            multiScroll.topAnchor.constraint(equalTo: mTitle.bottomAnchor, constant: 6),
            multiScroll.leadingAnchor.constraint(equalTo: card2.leadingAnchor, constant: 12),
            multiScroll.trailingAnchor.constraint(equalTo: card2.trailingAnchor, constant: -12),
            multiScroll.heightAnchor.constraint(equalToConstant: 54),

            mr.topAnchor.constraint(equalTo: multiScroll.bottomAnchor, constant: 8),
            mr.leadingAnchor.constraint(equalTo: card2.leadingAnchor, constant: 12),
            mr.trailingAnchor.constraint(equalTo: card2.trailingAnchor, constant: -12),
            mr.bottomAnchor.constraint(equalTo: card2.bottomAnchor, constant: -10)
        ])

        cmpModeSeg.selectedSegment = 0
        cmpModeSeg.target = self; cmpModeSeg.action = #selector(onCompareModeChanged)
        cmpModeSeg.translatesAutoresizingMaskIntoConstraints = false

        cmpStatusLbl.font = .systemFont(ofSize: 11.5); cmpStatusLbl.textColor = DSColors.textSecondary
        cmpStatusLbl.translatesAutoresizingMaskIntoConstraints = false

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true; scroll.borderType = .bezelBorder; scroll.translatesAutoresizingMaskIntoConstraints = false
        for (id, t, w) in [("col1", "File / Relative Path", 340), ("col2", "Status / Policy", 170), ("col3", "Size", 95), ("col4", "Details / Path", 300)] {
            let c = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id)); c.title = t; c.width = CGFloat(w)
            cmpTable.addTableColumn(c)
        }
        cmpTable.dataSource = self; cmpTable.delegate = self; cmpTable.rowHeight = 25; cmpTable.tag = 5
        cmpTable.target = self; cmpTable.doubleAction = #selector(actionViewSelectedTextDiff)
        scroll.documentView = cmpTable

        [titleLbl, subLbl, card1, card2, cmpModeSeg, cmpStatusLbl, scroll].forEach { v.addSubview($0) }
        NSLayoutConstraint.activate([
            titleLbl.topAnchor.constraint(equalTo: v.topAnchor, constant: 14),
            titleLbl.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20),
            subLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 2),
            subLbl.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20),

            card1.topAnchor.constraint(equalTo: subLbl.bottomAnchor, constant: 10),
            card1.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20),
            card1.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -20),

            card2.topAnchor.constraint(equalTo: card1.bottomAnchor, constant: 8),
            card2.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20),
            card2.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -20),

            cmpModeSeg.topAnchor.constraint(equalTo: card2.bottomAnchor, constant: 10),
            cmpModeSeg.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20),

            cmpStatusLbl.centerYAnchor.constraint(equalTo: cmpModeSeg.centerYAnchor),
            cmpStatusLbl.leadingAnchor.constraint(equalTo: cmpModeSeg.trailingAnchor, constant: 12),
            cmpStatusLbl.trailingAnchor.constraint(lessThanOrEqualTo: v.trailingAnchor, constant: -20),

            scroll.topAnchor.constraint(equalTo: cmpModeSeg.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20),
            scroll.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -20),
            scroll.bottomAnchor.constraint(equalTo: bottom.topAnchor, constant: -10)
        ])

        let diffBtn = NSButton(title: "View Line-by-Line Text Diff", target: self, action: #selector(actionViewSelectedTextDiff))
        diffBtn.bezelStyle = .rounded; diffBtn.translatesAutoresizingMaskIntoConstraints = false
        bottom.addSubview(diffBtn)
        NSLayoutConstraint.activate([
            diffBtn.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 20),
            diffBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor)
        ])
    }

    // MARK: - VIEW 6: History & Restore

    func buildHistoryView() {
        let v = registerView("history")
        let bottom = makeBottomBar(in: v)

        let titleLbl = NSTextField(labelWithString: "History & Restore")
        titleLbl.font = .systemFont(ofSize: 20, weight: .bold); titleLbl.translatesAutoresizingMaskIntoConstraints = false
        let subLbl = NSTextField(labelWithString: "Restore individual files or entire cleanup batches back to their exact original paths")
        subLbl.font = .systemFont(ofSize: 12); subLbl.textColor = DSColors.textSecondary; subLbl.translatesAutoresizingMaskIntoConstraints = false

        let refBtn = NSButton(title: "Refresh", target: self, action: #selector(actionRefreshHistory))
        refBtn.bezelStyle = .rounded; refBtn.controlSize = .small
        let clearBtn = NSButton(title: "Clear Log", target: self, action: #selector(actionClearHistory))
        clearBtn.bezelStyle = .rounded; clearBtn.bezelColor = NSColor(hex: "#F54B4B"); clearBtn.controlSize = .small
        let topBtns = NSStackView(views: [refBtn, clearBtn])
        topBtns.orientation = .horizontal; topBtns.spacing = 8; topBtns.translatesAutoresizingMaskIntoConstraints = false

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true; scroll.borderType = .bezelBorder; scroll.translatesAutoresizingMaskIntoConstraints = false
        for (id, t, w) in [("batch", "Batch", 86), ("date", "Date", 125), ("action", "Action", 80), ("size", "Size", 80), ("status", "Status", 90), ("orig", "Original Path", 420)] {
            let c = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id)); c.title = t; c.width = CGFloat(w)
            historyTable.addTableColumn(c)
        }
        historyTable.dataSource = self; historyTable.delegate = self; historyTable.rowHeight = 26; historyTable.tag = 6
        scroll.documentView = historyTable

        [titleLbl, subLbl, topBtns, scroll].forEach { v.addSubview($0) }
        NSLayoutConstraint.activate([
            titleLbl.topAnchor.constraint(equalTo: v.topAnchor, constant: 16),
            titleLbl.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20),
            subLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 2),
            subLbl.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20),
            topBtns.centerYAnchor.constraint(equalTo: titleLbl.centerYAnchor),
            topBtns.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -20),
            scroll.topAnchor.constraint(equalTo: subLbl.bottomAnchor, constant: 12),
            scroll.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20),
            scroll.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -20),
            scroll.bottomAnchor.constraint(equalTo: bottom.topAnchor, constant: -12)
        ])

        historyStatusLbl.font = .systemFont(ofSize: 12); historyStatusLbl.textColor = DSColors.textSecondary; historyStatusLbl.translatesAutoresizingMaskIntoConstraints = false
        let restoreOneBtn = NSButton(title: "Restore Selected File", target: self, action: #selector(actionRestoreSelectedFile))
        restoreOneBtn.bezelStyle = .rounded; restoreOneBtn.bezelColor = NSColor(hex: "#1E96EB"); restoreOneBtn.translatesAutoresizingMaskIntoConstraints = false
        let restoreBatchBtn = NSButton(title: "Restore Entire Batch", target: self, action: #selector(actionRestoreSelectedBatch))
        restoreBatchBtn.bezelStyle = .rounded; restoreBatchBtn.translatesAutoresizingMaskIntoConstraints = false

        [historyStatusLbl, restoreOneBtn, restoreBatchBtn].forEach { bottom.addSubview($0) }
        NSLayoutConstraint.activate([
            historyStatusLbl.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 20),
            historyStatusLbl.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            restoreOneBtn.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -20),
            restoreOneBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            restoreBatchBtn.trailingAnchor.constraint(equalTo: restoreOneBtn.leadingAnchor, constant: -10),
            restoreBatchBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor)
        ])
    }

    // MARK: - VIEW 7: Preferences (4-Tab macOS Segmented Preferences)

    func buildPreferencesView() {
        let v = registerView("preferences")
        let bottom = makeBottomBar(in: v)

        let titleLbl = NSTextField(labelWithString: "Preferences")
        titleLbl.font = .systemFont(ofSize: 20, weight: .bold); titleLbl.translatesAutoresizingMaskIntoConstraints = false
        let subLbl = NSTextField(labelWithString: "Configure scan defaults, auto-selection priority, removal safety, protected & excluded folders")
        subLbl.font = .systemFont(ofSize: 12); subLbl.textColor = DSColors.textSecondary; subLbl.translatesAutoresizingMaskIntoConstraints = false

        prefTabSeg.selectedSegment = 0
        prefTabSeg.target = self; prefTabSeg.action = #selector(onPrefTabChanged)
        prefTabSeg.translatesAutoresizingMaskIntoConstraints = false

        // Pane 0: Scan & Performance
        let p0 = makeCard()
        let p0Stack = NSStackView()
        p0Stack.orientation = .vertical; p0Stack.alignment = .leading; p0Stack.spacing = 14; p0Stack.translatesAutoresizingMaskIntoConstraints = false
        p0.addSubview(p0Stack)
        NSLayoutConstraint.activate([
            p0Stack.topAnchor.constraint(equalTo: p0.topAnchor, constant: 20),
            p0Stack.leadingAnchor.constraint(equalTo: p0.leadingAnchor, constant: 20),
            p0Stack.trailingAnchor.constraint(equalTo: p0.trailingAnchor, constant: -20)
        ])
        p0Stack.addArrangedSubview(makePrefRow("Min File Size (bytes)", prefMinSizeField, width: 140))
        p0Stack.addArrangedSubview(makePrefRow("Max File Size (bytes, 0 = unlimited)", prefMaxSizeField, width: 140))
        p0Stack.addArrangedSubview(makePrefRow("Worker Threads (1–16)", prefWorkersField, width: 80))
        p0Stack.addArrangedSubview(prefHiddenChk)
        p0Stack.addArrangedSubview(prefSymlinksChk)

        // Pane 1: Auto-Select & Priority
        let p1 = makeCard(); p1.isHidden = true
        let p1Stack = NSStackView()
        p1Stack.orientation = .vertical; p1Stack.alignment = .leading; p1Stack.spacing = 14; p1Stack.translatesAutoresizingMaskIntoConstraints = false
        p1.addSubview(p1Stack)
        NSLayoutConstraint.activate([
            p1Stack.topAnchor.constraint(equalTo: p1.topAnchor, constant: 20),
            p1Stack.leadingAnchor.constraint(equalTo: p1.leadingAnchor, constant: 20),
            p1Stack.trailingAnchor.constraint(equalTo: p1.trailingAnchor, constant: -20)
        ])
        prefAutoRulePopup.addItems(withTitles: ["Keep Newest", "Keep Oldest", "Keep Shortest Path", "Keep Longest Path", "Keep Shortest Name"])
        p1Stack.addArrangedSubview(makePrefRow("Default Auto-Select Rule", prefAutoRulePopup, width: 200))
        let chainLbl = NSTextField(labelWithString: "Priority Auto-Select Rule Chain (comma-separated, evaluated in order by Smart Select):")
        chainLbl.font = .systemFont(ofSize: 12); chainLbl.textColor = DSColors.textSecondary
        prefPriorityChainField.placeholderString = "keep_newest, keep_shortest_name, keep_shortest_path"
        prefPriorityChainField.widthAnchor.constraint(equalToConstant: 560).isActive = true
        p1Stack.addArrangedSubview(chainLbl)
        p1Stack.addArrangedSubview(prefPriorityChainField)

        // Pane 2: Removal & Safety
        let p2 = makeCard(); p2.isHidden = true
        let p2Stack = NSStackView()
        p2Stack.orientation = .vertical; p2Stack.alignment = .leading; p2Stack.spacing = 14; p2Stack.translatesAutoresizingMaskIntoConstraints = false
        p2.addSubview(p2Stack)
        NSLayoutConstraint.activate([
            p2Stack.topAnchor.constraint(equalTo: p2.topAnchor, constant: 20),
            p2Stack.leadingAnchor.constraint(equalTo: p2.leadingAnchor, constant: 20),
            p2Stack.trailingAnchor.constraint(equalTo: p2.trailingAnchor, constant: -20)
        ])
        prefDeleteModePopup.addItems(withTitles: ["Move to Trash (Safe)", "Replace with Hardlinks", "Move to Custom Folder", "Permanent Delete"])
        p2Stack.addArrangedSubview(makePrefRow("Default Removal Mode", prefDeleteModePopup, width: 220))
        p2Stack.addArrangedSubview(prefAllowAllChk)

        // Pane 3: Protected & Exclude
        let p3 = makeCard(); p3.isHidden = true
        let p3Stack = NSStackView()
        p3Stack.orientation = .vertical; p3Stack.alignment = .leading; p3Stack.spacing = 12; p3Stack.translatesAutoresizingMaskIntoConstraints = false
        p3.addSubview(p3Stack)
        NSLayoutConstraint.activate([
            p3Stack.topAnchor.constraint(equalTo: p3.topAnchor, constant: 20),
            p3Stack.leadingAnchor.constraint(equalTo: p3.leadingAnchor, constant: 20),
            p3Stack.trailingAnchor.constraint(equalTo: p3.trailingAnchor, constant: -20)
        ])
        let protLbl = NSTextField(labelWithString: "Protected Folders (Never Auto-Select / Delete From, comma-separated):")
        protLbl.font = .systemFont(ofSize: 12); protLbl.textColor = DSColors.textSecondary
        prefProtectedField.placeholderString = "/Users/you/Documents/Originals, /Users/you/Work/Archive"
        prefProtectedField.widthAnchor.constraint(equalToConstant: 600).isActive = true

        let exclLbl = NSTextField(labelWithString: "Excluded Folder Names (comma-separated):")
        exclLbl.font = .systemFont(ofSize: 12); exclLbl.textColor = DSColors.textSecondary
        prefExcludeField.placeholderString = ".git, node_modules, __pycache__, .Trash"
        prefExcludeField.widthAnchor.constraint(equalToConstant: 600).isActive = true

        p3Stack.addArrangedSubview(protLbl)
        p3Stack.addArrangedSubview(prefProtectedField)
        p3Stack.addArrangedSubview(exclLbl)
        p3Stack.addArrangedSubview(prefExcludeField)

        prefPanes = [p0, p1, p2, p3]
        [titleLbl, subLbl, prefTabSeg, p0, p1, p2, p3].forEach { v.addSubview($0) }

        NSLayoutConstraint.activate([
            titleLbl.topAnchor.constraint(equalTo: v.topAnchor, constant: 16),
            titleLbl.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20),
            subLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 2),
            subLbl.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20),
            prefTabSeg.topAnchor.constraint(equalTo: subLbl.bottomAnchor, constant: 14),
            prefTabSeg.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20)
        ])
        for p in prefPanes {
            NSLayoutConstraint.activate([
                p.topAnchor.constraint(equalTo: prefTabSeg.bottomAnchor, constant: 14),
                p.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20),
                p.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -20),
                p.heightAnchor.constraint(equalToConstant: 280)
            ])
        }

        let resetBtn = NSButton(title: "Reset Defaults", target: self, action: #selector(actionResetPreferences))
        resetBtn.bezelStyle = .rounded; resetBtn.translatesAutoresizingMaskIntoConstraints = false
        let saveBtn = NSButton(title: "Save Preferences", target: self, action: #selector(actionSavePreferences))
        saveBtn.bezelStyle = .rounded; saveBtn.bezelColor = NSColor(hex: "#1E96EB"); saveBtn.translatesAutoresizingMaskIntoConstraints = false
        bottom.addSubview(resetBtn); bottom.addSubview(saveBtn)
        NSLayoutConstraint.activate([
            resetBtn.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 20),
            resetBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            saveBtn.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -20),
            saveBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor)
        ])
    }

    private func makePrefRow(_ label: String, _ control: NSView, width: CGFloat) -> NSStackView {
        let lbl = NSTextField(labelWithString: label)
        lbl.font = .systemFont(ofSize: 12.5, weight: .medium)
        lbl.widthAnchor.constraint(equalToConstant: 260).isActive = true
        control.widthAnchor.constraint(equalToConstant: width).isActive = true
        let row = NSStackView(views: [lbl, control])
        row.orientation = .horizontal; row.spacing = 12
        return row
    }

    // MARK: - Menu Bar

    func buildMenuBar() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About DupSweep", action: #selector(actionAbout), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Preferences…", action: #selector(actionOpenPrefs), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit DupSweep", action: #selector(quitCleanly), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        let viewItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        let toggleDarkItem = NSMenuItem(title: "Toggle Dark / Light Mode", action: #selector(actionToggleDarkMode), keyEquivalent: "D")
        toggleDarkItem.keyEquivalentModifierMask = [.command, .shift]
        viewMenu.addItem(toggleDarkItem)
        viewItem.submenu = viewMenu
        mainMenu.addItem(viewItem)

        NSApp.mainMenu = mainMenu
    }

    // MARK: - State Loading & Helpers

    func loadInitialState() {
        let home = NSHomeDirectory()
        photoPathField.stringValue = (home as NSString).appendingPathComponent("Pictures")
        audioPathField.stringValue = (home as NSString).appendingPathComponent("Music")
        folderPathField.stringValue = (home as NSString).appendingPathComponent("Documents")
        updateSelectedFoldersUI()
        syncPreferencesUI()
        refreshHistory()
    }

    func showToast(_ message: String) {
        toastView.showMessage(message)
    }

    func updateSelectedFoldersUI() {
        ovSelectedChips.setPaths(selectedScanFolders)
        dupSelectedChips.setPaths(selectedScanFolders, alignLeft: true)
        ovClearBtn.isHidden = selectedScanFolders.isEmpty

        let primaryPath = selectedScanFolders.first ?? NSHomeDirectory()
        ovHeroIcon.image = NSWorkspace.shared.icon(forFile: primaryPath)
        if selectedScanFolders.count > 1 {
            ovFolderNameLbl.stringValue = "\(selectedScanFolders.count) folders selected"
            let names = selectedScanFolders.prefix(3).map { ($0 as NSString).lastPathComponent }.joined(separator: ", ")
            ovBreadcrumbLbl.stringValue = "📁 \(names)\(selectedScanFolders.count > 3 ? " …" : "")"
        } else {
            ovFolderNameLbl.stringValue = (primaryPath as NSString).lastPathComponent
            let parts = (primaryPath as NSString).pathComponents.filter { $0 != "/" }
            if parts.isEmpty {
                ovBreadcrumbLbl.stringValue = "🖥 Macintosh HD"
            } else {
                ovBreadcrumbLbl.stringValue = "🖥 Macintosh HD  ›  " + parts.map { "📁 \($0)" }.joined(separator: "  ›  ")
            }
        }
    }

    func pickFolder(title: String = "Choose Folder") -> String? {
        let p = NSOpenPanel()
        p.title = title
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.allowsMultipleSelection = false
        return p.runModal() == .OK ? p.url?.path : nil
    }

    func showAlert(_ title: String, _ message: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = message
        a.runModal()
    }

    func addQuickFolder(_ sub: String) {
        let path = (NSHomeDirectory() as NSString).appendingPathComponent(sub)
        if !selectedScanFolders.contains(path) {
            selectedScanFolders.append(path)
            updateSelectedFoldersUI()
        }
    }

    // MARK: - Actions: Overview & Scanning

    @objc func actionQuickDesktop() { addQuickFolder("Desktop") }
    @objc func actionQuickDocuments() { addQuickFolder("Documents") }
    @objc func actionQuickDownloads() { addQuickFolder("Downloads") }
    @objc func actionQuickPictures() { addQuickFolder("Pictures") }
    @objc func actionQuickMusic() { addQuickFolder("Music") }
    @objc func actionQuickMovies() { addQuickFolder("Movies") }

    @objc func actionAddFolder() {
        let p = NSOpenPanel()
        p.canChooseFiles = false; p.canChooseDirectories = true; p.allowsMultipleSelection = true
        if p.runModal() == .OK {
            for u in p.urls where !selectedScanFolders.contains(u.path) {
                selectedScanFolders.append(u.path)
            }
            updateSelectedFoldersUI()
        }
    }

    @objc func actionAddTypedPath() {
        let raw = dupPathInput.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        let path = (raw as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: path) else {
            showAlert("Folder Not Found", "The path does not exist: \(path)")
            return
        }
        if !selectedScanFolders.contains(path) {
            selectedScanFolders.append(path)
            updateSelectedFoldersUI()
        }
        dupPathInput.stringValue = ""
    }

    @objc func actionClearFolders() {
        selectedScanFolders.removeAll()
        updateSelectedFoldersUI()
    }

    @objc func actionOverviewChangeFolders() {
        ovWelcomeWrap.isHidden = false
        ovStatsWrap.isHidden = true
        ovBtnNewScan.isHidden = true
        ovBtnRescan.isHidden = true
        ovBtnReview.isHidden = true
        ovBtnScanNow.isHidden = false
    }

    @objc func onOverviewChartToggle() {
        let showBar = (ovChartToggle.selectedSegment == 1)
        ovPieWrap.isHidden = showBar
        ovBarChart.isHidden = !showBar
    }

    @objc func actionJumpToDuplicates() { switchToView("duplicates") }
    @objc func actionJumpToHistory() { switchToView("history") }
    @objc func actionDismissCongrats() { dupCongratsBanner.isHidden = true }

    @objc func actionStartDuplicateScan() {
        if selectedScanFolders.isEmpty {
            let typed = dupPathInput.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !typed.isEmpty {
                selectedScanFolders = [(typed as NSString).expandingTildeInPath]
                updateSelectedFoldersUI()
            } else if currentViewId == "overview" {
                selectedScanFolders = [NSHomeDirectory()]
                updateSelectedFoldersUI()
            } else if let picked = pickFolder(title: "Choose Folder to Scan") {
                selectedScanFolders = [picked]
                updateSelectedFoldersUI()
            } else { return }
        }

        switchToView("duplicates")
        dupSearchDrawer.isHidden = false
        dupStartBtn.isEnabled = false
        dupCancelBtn.isHidden = false
        dupProgressBar.doubleValue = 0
        dupProgressLbl.stringValue = "Scanning folders…"

        var settings = store.getSettings()
        if let kb = Int64(dupMinSizeField.stringValue.trimmingCharacters(in: .whitespaces)), kb > 0 {
            settings.minSizeBytes = kb * 1024
        }
        settings.includeHidden = (dupIncludeHiddenChk.state == .on)

        let roots = selectedScanFolders
        engine.resetCancel()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let result = self.engine.scanDuplicates(roots: roots, settings: settings) { [weak self] prog in
                DispatchQueue.main.async {
                    self?.dupProgressBar.doubleValue = prog.progress
                    self?.dupProgressLbl.stringValue = "\(prog.phase) · \(prog.scannedFiles) files"
                }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.dupStartBtn.isEnabled = true
                self.dupCancelBtn.isHidden = true
                self.dupSearchDrawer.isHidden = true
                self.selectedDupGroupIdx = nil
                self.dupProgressBar.doubleValue = 1.0
                self.dupProgressLbl.stringValue = String(format: "Done in %.1fs · %d duplicate groups (%@ reclaimable)", result.durationSec, result.groups.count, DSConstants.formatSize(result.totalReclaimableBytes))
                self.applyScanResult(result)
            }
        }
    }

    @objc func actionCancelScan() {
        engine.cancel()
        dupProgressLbl.stringValue = "Cancelling…"
    }

    func applyScanResult(_ result: ScanResult) {
        currentScanResult = result
        let totalExtra = result.totalDuplicateFiles
        let wastedStr = DSConstants.formatSize(result.totalReclaimableBytes)

        // Update Sidebar badge
        navButtons["duplicates"]?.setBadge(result.groups.count)

        // Update Overview Dashboard
        ovKpiScanned.setValue("\(result.totalFilesScanned)")
        ovKpiGroups.setValue("\(result.groups.count)")
        ovKpiCopies.setValue("\(totalExtra)")
        ovKpiWasted.setValue(wastedStr)

        dupKpiScanned.setValue("\(result.totalFilesScanned)")
        dupKpiGroups.setValue("\(result.groups.count)")
        dupKpiCopies.setValue("\(totalExtra)")
        dupKpiWasted.setValue(wastedStr)

        let breakdown = result.categoryBreakdown
        ovDonutChart.slices = breakdown
        ovDonutChart.centerText = wastedStr
        ovBarChart.slices = breakdown

        ovLegendStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for item in breakdown.prefix(8) {
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 5
            dot.layer?.backgroundColor = DSConstants.categoryColor(item.category).cgColor
            dot.widthAnchor.constraint(equalToConstant: 10).isActive = true
            dot.heightAnchor.constraint(equalToConstant: 10).isActive = true
            let lbl = NSTextField(labelWithString: "\(item.category) — \(DSConstants.formatSize(item.bytes)) (\(item.count) extra)")
            lbl.font = .systemFont(ofSize: 12.5, weight: .medium)
            let row = NSStackView(views: [dot, lbl])
            row.orientation = .horizontal; row.spacing = 8; row.alignment = .centerY
            ovLegendStack.addArrangedSubview(row)
        }

        ovWelcomeWrap.isHidden = true
        ovStatsWrap.isHidden = false
        ovBtnNewScan.isHidden = false
        ovBtnRescan.isHidden = false
        ovBtnReview.isHidden = false
        ovBtnScanNow.isHidden = true

        // Update Duplicate Files header buttons
        dupSaveSessBtn.isEnabled = true
        dupExportCsvBtn.isEnabled = true
        dupExportJsonBtn.isEnabled = true

        rebuildDupRows()
    }

    @objc func actionToggleDupSearchDrawer() {
        dupSearchDrawer.isHidden.toggle()
        if !dupSearchDrawer.isHidden {
            window.makeFirstResponder(dupSearchField)
        }
    }

    func showSmartSelectMenu(from anchor: NSView) {
        let menu = NSMenu(title: "Smart Select")
        let rules: [(String, Int)] = [
            ("Keep Newest", 0),
            ("Keep Oldest", 1),
            ("Keep Shortest Path", 2),
            ("Keep Longest Path", 3),
            ("Keep Shortest Name", 4),
            ("Clear Selection", 6)
        ]
        for (title, tag) in rules {
            let item = NSMenuItem(title: title, action: #selector(actionSmartMenuRule(_:)), keyEquivalent: "")
            item.target = self
            item.tag = tag
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let bulk = NSMenuItem(title: "Bulk Select Duplicates by Folder…", action: #selector(actionBulkSelectByFolder), keyEquivalent: "")
        bulk.target = self
        menu.addItem(bulk)
        menu.addItem(.separator())
        let saveItem = NSMenuItem(title: "Save Session", action: #selector(actionSaveCurrentSession), keyEquivalent: "")
        saveItem.target = self
        menu.addItem(saveItem)
        let loadItem = NSMenuItem(title: "Load Session…", action: #selector(actionOpenSessionsModal), keyEquivalent: "")
        loadItem.target = self
        menu.addItem(loadItem)
        let csvItem = NSMenuItem(title: "Export CSV…", action: #selector(actionExportCSV), keyEquivalent: "")
        csvItem.target = self
        menu.addItem(csvItem)
        let jsonItem = NSMenuItem(title: "Export JSON…", action: #selector(actionExportJSON), keyEquivalent: "")
        jsonItem.target = self
        menu.addItem(jsonItem)

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.height + 4), in: anchor)
    }

    @objc func actionSmartMenuRule(_ sender: NSMenuItem) {
        dupRulePopup.selectItem(at: sender.tag)
        actionApplyRule()
    }

    func rebuildDupRows() {
        filteredDupGroupIndices.removeAll()
        duplicateFlatRows.removeAll()
        guard let res = currentScanResult else {
            selectedDupGroupIdx = nil
            dupLeftRangeLbl.stringValue = "No duplicates yet"
            dupEmptyStatsLbl.stringValue = "0 groups  |  0 files  |  0 B"
            dupEmptyStateWrap.isHidden = false
            dupDetailWrap.isHidden = true
            dupTable.reloadData()
            dupCopiesTable.reloadData()
            updateDupSelectionUI()
            return
        }

        let catFilter = dupCategoryPopup.indexOfSelectedItem > 0 ? (dupCategoryPopup.titleOfSelectedItem ?? "") : ""
        let query = dupSearchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        onlySelectedFilter = (dupFilterSeg.selectedSegment == 1)

        let heapFiltered = Set(DSScanEngine.filterSmartHeap(groups: res.groups, heapType: currentHeapType, pattern: currentHeapPattern).map { $0.id })

        var indexed: [(Int, DuplicateGroup)] = []
        for (idx, g) in res.groups.enumerated() {
            if !heapFiltered.contains(g.id) { continue }
            if !catFilter.isEmpty && g.category != catFilter { continue }
            if onlySelectedFilter && g.selectedCount == 0 { continue }
            if !query.isEmpty && !g.files.contains(where: { $0.name.lowercased().contains(query) || $0.path.lowercased().contains(query) }) { continue }
            indexed.append((idx, g))
        }

        switch dupSortPopup.indexOfSelectedItem {
        case 1: indexed.sort { $0.1.size > $1.1.size }
        case 2: indexed.sort { $0.1.files.count > $1.1.files.count }
        case 3: indexed.sort { ($0.1.files.first?.name ?? "") < ($1.1.files.first?.name ?? "") }
        default: indexed.sort { ($0.1.size * Int64($0.1.files.count)) > ($1.1.size * Int64($1.1.files.count)) }
        }

        filteredDupGroupIndices = indexed.map { $0.0 }

        // Dynamic Nektony header label (e.g. "From 100 KB to 1 MB")
        if indexed.isEmpty {
            dupLeftRangeLbl.stringValue = "No matching groups"
        } else {
            let totals = indexed.map { $0.1.size * Int64($0.1.files.count) }
            let lo = totals.min() ?? 0
            let hi = totals.max() ?? 0
            if lo == hi {
                dupLeftRangeLbl.stringValue = "\(indexed.count) group · \(DSConstants.formatSize(hi))"
            } else {
                dupLeftRangeLbl.stringValue = "From \(DSConstants.formatSize(lo)) to \(DSConstants.formatSize(hi))"
            }
        }

        // Dynamic Nektony Empty-State Stats ("1 group  |  2 files  |  963 KB")
        let totalGroups = indexed.count
        let totalFiles = indexed.reduce(0) { $0 + $1.1.files.count }
        let totalSizeBytes = indexed.reduce(Int64(0)) { $0 + ($1.1.size * Int64($1.1.files.count)) }
        let gWord = totalGroups == 1 ? "group" : "groups"
        let fWord = totalFiles == 1 ? "file" : "files"
        dupEmptyStatsLbl.stringValue = "\(totalGroups) \(gWord)  |  \(totalFiles) \(fWord)  |  \(DSConstants.formatSize(totalSizeBytes))"

        // Preserve selected group if still visible
        if let selG = selectedDupGroupIdx, !filteredDupGroupIndices.contains(selG) {
            selectedDupGroupIdx = nil
        }

        dupTable.reloadData()
        if let selG = selectedDupGroupIdx, let rowIdx = filteredDupGroupIndices.firstIndex(of: selG) {
            dupTable.selectRowIndexes(IndexSet(integer: rowIdx), byExtendingSelection: false)
            refreshSelectedGroupDetail()
        } else {
            dupEmptyStateWrap.isHidden = false
            dupDetailWrap.isHidden = true
            dupCopiesTable.reloadData()
        }
        updateDupSelectionUI()
    }

    func refreshSelectedGroupDetail() {
        guard let gi = selectedDupGroupIdx, let res = currentScanResult, gi < res.groups.count else {
            dupEmptyStateWrap.isHidden = false
            dupDetailWrap.isHidden = true
            return
        }
        let g = res.groups[gi]
        let name = g.files.first?.name ?? "Duplicate Group"
        let totalSz = g.size * Int64(g.files.count)
        dupDetailHeaderLbl.stringValue = "\(name)  ·  \(g.files.count) copies  ·  Total \(DSConstants.formatSize(totalSz))"
        dupEmptyStateWrap.isHidden = true
        dupDetailWrap.isHidden = false
        dupCopiesTable.reloadData()
        if !g.files.isEmpty {
            let cur = dupCopiesTable.selectedRow
            let targetRow = (cur >= 0 && cur < g.files.count) ? cur : 0
            dupCopiesTable.selectRowIndexes(IndexSet(integer: targetRow), byExtendingSelection: false)
            updatePreviewForCurrentCopy()
        }
    }

    func updateDupSelectionUI() {
        var cnt = 0
        var bytes: Int64 = 0
        if let res = currentScanResult {
            for g in res.groups {
                cnt += g.selectedCount
                bytes += g.selectedBytes
            }
        }
        dupSelectionBadge.stringValue = "\(cnt) selected (\(DSConstants.formatSize(bytes)))"
        let hasSel = cnt > 0
        dupHardlinkBtn.isEnabled = hasSel
        dupMoveBtn.isEnabled = hasSel
        dupReviewBtn.isEnabled = hasSel
        dupReviewPillBtn.isEnabled = hasSel
    }

    @objc func onDupFilterChanged() { rebuildDupRows() }

    @objc func onHeapChanged() {
        let map = ["all", "large", "same_folder", "old", "media", "pattern"]
        let idx = dupHeapPopup.indexOfSelectedItem
        currentHeapType = (idx >= 0 && idx < map.count) ? map[idx] : "all"
        if currentHeapType == "pattern" {
            let a = NSAlert()
            a.messageText = "Custom Smart Heap Pattern"
            a.informativeText = "Enter filename or path text to filter duplicate groups:"
            let tf = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
            tf.stringValue = currentHeapPattern
            a.accessoryView = tf
            a.addButton(withTitle: "Filter")
            a.addButton(withTitle: "Cancel")
            if a.runModal() == .alertFirstButtonReturn {
                currentHeapPattern = tf.stringValue
            }
        }
        rebuildDupRows()
    }

    @objc func actionSmartSelect() {
        guard var res = currentScanResult else { return }
        let s = store.getSettings()
        DSScanEngine.applyPriorityAutoSelect(
            groups: &res.groups,
            priorityRules: s.priorityChain,
            protectedDirs: s.protectedDirs,
            allowRemoveAll: s.allowRemoveAllCopies
        )
        currentScanResult = res
        rebuildDupRows()
    }

    @objc func actionApplyRule() {
        guard var res = currentScanResult else { return }
        let rules = ["keep_newest", "keep_oldest", "keep_shortest_path", "keep_longest_path", "keep_shortest_name", "select_in_folder", "clear_all"]
        let idx = dupRulePopup.indexOfSelectedItem
        let rule = (idx >= 0 && idx < rules.count) ? rules[idx] : "keep_newest"
        var targetFolder = ""
        if rule == "select_in_folder" {
            guard let picked = pickFolder(title: "Select Duplicates Inside Folder") else { return }
            targetFolder = picked
        }
        DSScanEngine.applyAutoSelectEx(
            groups: &res.groups,
            rule: rule,
            targetFolder: targetFolder,
            allowRemoveAll: store.getSettings().allowRemoveAllCopies
        )
        currentScanResult = res
        rebuildDupRows()
    }

    @objc func actionReviewAndRemoveDups() {
        guard let res = currentScanResult else { return }
        let selectedFiles = res.groups.flatMap { $0.files.filter { $0.selected } }
        guard !selectedFiles.isEmpty else { return }
        let panel = DSReviewRemovePanel(files: selectedFiles, defaultMode: store.getSettings().defaultDeleteMode) { [weak self] mode in
            self?.executeDupCleanup(mode: mode)
        }
        window.beginSheet(panel)
    }

    @objc func actionHardLinkDups() { executeDupCleanup(mode: .hardlink) }
    @objc func actionMoveDups() { executeDupCleanup(mode: .move) }

    func executeDupCleanup(mode: DSActionMode) {
        guard let res = currentScanResult else { return }
        var moveDir: URL? = nil
        if mode == .move {
            guard let picked = pickFolder(title: "Move Selected Duplicates To") else { return }
            moveDir = URL(fileURLWithPath: picked, isDirectory: true)
        }
        let summary = actions.executeAction(mode: mode, groups: res.groups, targetFolder: moveDir, store: store)

        // Remove acted-upon files from live groups
        var updated = res
        for i in (0..<updated.groups.count).reversed() {
            updated.groups[i].files.removeAll { $0.selected && !FileManager.default.fileExists(atPath: $0.path) }
            if updated.groups[i].files.count < 2 {
                updated.groups.remove(at: i)
            }
        }
        applyScanResult(updated)

        dupCongratsLabel.stringValue = "✓ Cleanup Complete! Processed \(summary.succeeded) file(s) · Freed \(DSConstants.formatSize(summary.bytesReclaimed))"
        dupCongratsBanner.isHidden = false
    }

    @objc func actionSaveCurrentSession() {
        guard let res = currentScanResult else { return }
        store.saveSession(res)
        showToast("✓ Session saved (\(res.groups.count) groups)")
    }

    @objc func actionOpenSessionsModal() {
        let list = store.listSessions()
        let panel = DSSessionsPanel(
            sessions: list,
            onLoad: { [weak self] id in
                if let loaded = self?.store.loadSession(id: id) {
                    self?.selectedScanFolders = loaded.roots
                    self?.updateSelectedFoldersUI()
                    self?.applyScanResult(loaded)
                    self?.switchToView("duplicates")
                }
            },
            onDelete: { [weak self] id in
                self?.store.deleteSession(id: id)
            }
        )
        window.beginSheet(panel)
    }

    @objc func actionExportCSV() { exportReport(format: "csv") }
    @objc func actionExportJSON() { exportReport(format: "json") }

    func exportReport(format: String) {
        guard let res = currentScanResult else { return }
        let sp = NSSavePanel()
        sp.nameFieldStringValue = "dupsweep-report.\(format)"
        if sp.runModal() == .OK, let url = sp.url {
            do {
                try actions.exportReport(result: res, format: format, to: url)
                showAlert("Export Complete", "Saved report to \(url.path)")
            } catch {
                showAlert("Export Failed", error.localizedDescription)
            }
        }
    }

    func selectedDupFile() -> DuplicateFileItem? {
        guard let gi = selectedDupGroupIdx, let res = currentScanResult, gi < res.groups.count else { return nil }
        let files = res.groups[gi].files
        guard !files.isEmpty else { return nil }
        let r = dupCopiesTable.selectedRow
        if r >= 0 && r < files.count { return files[r] }
        return files.first
    }

    @objc func actionQuickLookSelectedDup() {
        guard selectedDupFile() != nil else {
            showToast("Select a file row first to Quick Look")
            return
        }
        guard let panel = QLPreviewPanel.shared() else { return }
        if QLPreviewPanel.sharedPreviewPanelExists() && panel.isVisible {
            panel.orderOut(nil)
        } else {
            panel.makeKeyAndOrderFront(nil)
            panel.reloadData()
        }
    }

    @objc func actionRevealSelectedDup() {
        guard let f = selectedDupFile() else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: f.path)])
    }

    @objc func actionOpenSelectedDup() {
        guard let f = selectedDupFile() else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: f.path))
    }

    @objc func actionTogglePreviewAudio() {
        guard let f = selectedDupFile() else { return }
        toggleAudioPlayback(path: f.path)
    }

    func toggleAudioPlayback(path: String) {
        if playingAudioPath == path, let s = activeSound, s.isPlaying {
            s.stop()
            playingAudioPath = nil
            dupPreviewPlayBtn.title = "▶ Play Audio"
            audioPlayBtn.title = "▶ Play / Stop Selected"
            return
        }
        activeSound?.stop()
        if let s = NSSound(contentsOfFile: path, byReference: true) {
            activeSound = s
            playingAudioPath = path
            s.play()
            dupPreviewPlayBtn.title = "■ Stop Audio"
            audioPlayBtn.title = "■ Stop Playing"
        }
    }

    // MARK: - Actions: Similar Photos

    @objc func actionPickPhotoFolder() {
        if let p = pickFolder(title: "Choose Photos Folder") { photoPathField.stringValue = p }
    }

    @objc func actionDetectPhotosLibrary() {
        let libs = DSScanEngine.detectPhotosLibraries()
        if let first = libs.first {
            photoPathField.stringValue = first
            photoStatusLbl.stringValue = "Found macOS Photos Library: \(first)"
        } else {
            showAlert("Photos Library Not Found", "No ~/Pictures/*.photoslibrary/originals folder was found.")
        }
    }

    @objc func onPhotoSliderChanged() {
        photoThreshLbl.stringValue = "\(Int(photoSlider.doubleValue))%"
    }

    @objc func actionScanSimilarPhotos() {
        let path = (photoPathField.stringValue as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: path) else {
            showAlert("Folder Not Found", "Please select a valid photos folder.")
            return
        }
        let thresh = Int(photoSlider.doubleValue)
        let settings = store.getSettings()
        photoStatusLbl.stringValue = "Scanning similar photos (ImageIO dHash @ \(thresh)%)…"
        engine.resetCancel()
        photoScanBtn.isEnabled = false
        photoCancelBtn.isHidden = false
        let t0 = CFAbsoluteTimeGetCurrent()
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let groups = self.engine.scanSimilarPhotos(roots: [path], settings: settings, threshold: thresh) { [weak self] prog in
                DispatchQueue.main.async {
                    self?.photoStatusLbl.stringValue = "\(prog.phase) · \(prog.scannedFiles) photos"
                }
            }
            let scannedCount = self.engine.lastPhotoScannedCount
            let elapsed = String(format: "%.1fs", CFAbsoluteTimeGetCurrent() - t0)
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.photoScanBtn.isEnabled = true
                self.photoCancelBtn.isHidden = true
                self.photoGroups = groups
                self.rebuildPhotoRows()
                if groups.isEmpty {
                    if scannedCount == 0 {
                        self.photoStatusLbl.stringValue = "No image files found here. Click 'Photos Library' or choose a folder with photos."
                    } else {
                        self.photoStatusLbl.stringValue = "Scanned \(scannedCount) photos in \(elapsed) — no similar groups at \(thresh)%. Try lowering slider to 75%."
                    }
                } else {
                    self.photoStatusLbl.stringValue = "Scanned \(scannedCount) photos in \(elapsed) — found \(groups.count) similar photo group(s)."
                }
                let has = !groups.isEmpty
                self.photoAutoBtn.isEnabled = has
                self.photoCompareBtn.isEnabled = has
                self.photoTrashBtn.isEnabled = has
            }
        }
    }

    func showPhotoSmartMenu(from anchor: NSView) {
        let menu = NSMenu(title: "Similar Photos")
        let s1 = NSMenuItem(title: "Smart Select (Keep Largest)", action: #selector(actionPhotoSmartSelect), keyEquivalent: "")
        s1.target = self; menu.addItem(s1)
        let s2 = NSMenuItem(title: "Compare Selected Group Side-by-Side…", action: #selector(actionOpenPhotoCompare), keyEquivalent: "")
        s2.target = self; menu.addItem(s2)
        menu.addItem(.separator())
        let s3 = NSMenuItem(title: "Choose Photos Folder…", action: #selector(actionPickPhotoFolder), keyEquivalent: "")
        s3.target = self; menu.addItem(s3)
        let s4 = NSMenuItem(title: "Use macOS Photos Library", action: #selector(actionDetectPhotosLibrary), keyEquivalent: "")
        s4.target = self; menu.addItem(s4)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.height + 4), in: anchor)
    }

    func rebuildPhotoRows() {
        selectedPhotoGroupIdx = nil
        let totalGroups = photoGroups.count
        let totalFiles = photoGroups.reduce(0) { $0 + $1.files.count }
        let totalBytes = photoGroups.reduce(Int64(0)) { $0 + ($1.size * Int64($1.files.count)) }
        photoLeftRangeLbl.stringValue = totalGroups == 0 ? "No similar photo groups" : "\(totalGroups) photo group\(totalGroups == 1 ? "" : "s")"
        photoEmptyStatsLbl.stringValue = "\(totalGroups) group\(totalGroups == 1 ? "" : "s")  |  \(totalFiles) photo\(totalFiles == 1 ? "" : "s")  |  \(DSConstants.formatSize(totalBytes))"
        photoEmptyStateWrap.isHidden = false
        photoDetailWrap.isHidden = true
        if totalGroups > 0 { photoSearchDrawer.isHidden = true }
        photoTable.reloadData()
        photoCopiesTable.reloadData()
        updatePhotoSelectionUI()
    }

    func refreshPhotoGroupDetail() {
        guard let gi = selectedPhotoGroupIdx, gi < photoGroups.count else {
            photoEmptyStateWrap.isHidden = false
            photoDetailWrap.isHidden = true
            return
        }
        let g = photoGroups[gi]
        let name = g.files.first?.name ?? "Photo Group"
        photoDetailHeaderLbl.stringValue = "\(name)  ·  \(g.files.count) similar photos  ·  Reclaimable \(DSConstants.formatSize(g.reclaimableBytes))"
        photoEmptyStateWrap.isHidden = true
        photoDetailWrap.isHidden = false
        photoCopiesTable.reloadData()
        if let first = g.files.first {
            photoCopiesTable.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            photoPreviewImg.image = NSWorkspace.shared.icon(forFile: first.path)
            DSImageIO.shared.loadThumbnailAsync(path: first.path, maxPixel: 480) { [weak self] img in
                if let img = img { self?.photoPreviewImg.image = img }
            }
        }
    }

    func updatePhotoSelectionUI() {
        let cnt = photoGroups.reduce(0) { $0 + $1.selectedCount }
        let bytes = photoGroups.reduce(Int64(0)) { $0 + $1.selectedBytes }
        photoSelectionBadge.stringValue = "\(cnt) selected (\(DSConstants.formatSize(bytes)))"
        photoReviewPillBtn.isEnabled = cnt > 0
        photoCompareBtn.isEnabled = !photoGroups.isEmpty
    }

    @objc func actionPhotoSmartSelect() {
        for gi in 0..<photoGroups.count {
            let bestIdx = photoGroups[gi].files.enumerated().max(by: { $0.element.size < $1.element.size })?.offset ?? 0
            for fi in 0..<photoGroups[gi].files.count {
                photoGroups[gi].files[fi].selected = (fi != bestIdx)
            }
        }
        photoTable.reloadData()
        photoCopiesTable.reloadData()
        updatePhotoSelectionUI()
    }

    @objc func actionOpenPhotoCompare() {
        let gIdx = selectedPhotoGroupIdx ?? 0
        guard gIdx >= 0 && gIdx < photoGroups.count else { return }
        let panel = DSPhotoComparePanel(group: photoGroups[gIdx]) { [weak self] updated in
            self?.photoGroups[gIdx] = updated
            self?.photoTable.reloadData()
            self?.photoCopiesTable.reloadData()
            self?.updatePhotoSelectionUI()
        }
        window.beginSheet(panel)
    }

    @objc func actionReviewRemovePhotos() {
        let sel = photoGroups.flatMap { $0.files.filter { $0.selected } }
        guard !sel.isEmpty else { showAlert("No Photos Selected", "Use checkboxes or Smart Select first."); return }
        let panel = DSReviewRemovePanel(files: sel, defaultMode: "trash") { [weak self] mode in
            guard let self = self else { return }
            let summary = self.actions.executeAction(mode: mode, groups: self.photoGroups, store: self.store)
            self.photoStatusLbl.stringValue = "Removed \(summary.succeeded) photo(s), freed \(DSConstants.formatSize(summary.bytesReclaimed))."
            self.actionScanSimilarPhotos()
        }
        window.beginSheet(panel)
    }

    // MARK: - Actions: Similar Audio

    func showAudioSmartMenu(from anchor: NSView) {
        let menu = NSMenu(title: "Similar Audio")
        let s1 = NSMenuItem(title: "Smart Select (Keep Largest)", action: #selector(actionAudioSmartSelect), keyEquivalent: "")
        s1.target = self; menu.addItem(s1)
        let s2 = NSMenuItem(title: "Play / Stop Selected Track", action: #selector(actionToggleSelectedAudio), keyEquivalent: "")
        s2.target = self; menu.addItem(s2)
        menu.addItem(.separator())
        let s3 = NSMenuItem(title: "Choose Music Folder…", action: #selector(actionPickAudioFolder), keyEquivalent: "")
        s3.target = self; menu.addItem(s3)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.height + 4), in: anchor)
    }

    @objc func actionPickAudioFolder() {
        if let p = pickFolder(title: "Choose Music Folder") { audioPathField.stringValue = p }
    }

    @objc func onAudioSliderChanged() {
        audioThreshLbl.stringValue = "\(Int(audioSlider.doubleValue))%"
    }

    @objc func actionScanSimilarAudio() {
        let path = (audioPathField.stringValue as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: path) else {
            showAlert("Folder Not Found", "Please select a valid music folder.")
            return
        }
        let thresh = Int(audioSlider.doubleValue)
        let settings = store.getSettings()
        audioSearchDrawer.isHidden = false
        audioStatusLbl.stringValue = "Scanning similar audio (@ \(thresh)%)…"
        engine.resetCancel()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let groups = self.engine.scanSimilarAudio(roots: [path], settings: settings, threshold: thresh) { [weak self] prog in
                DispatchQueue.main.async {
                    self?.audioStatusLbl.stringValue = "\(prog.phase) · \(prog.scannedFiles) tracks"
                }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.audioGroups = groups
                self.rebuildAudioRows()
                self.audioStatusLbl.stringValue = "Found \(groups.count) similar audio group(s)."
                let has = !groups.isEmpty
                self.audioAutoBtn.isEnabled = has
                self.audioPlayBtn.isEnabled = has
                self.audioTrashBtn.isEnabled = has
            }
        }
    }

    func rebuildAudioRows() {
        selectedAudioGroupIdx = nil
        let totalGroups = audioGroups.count
        let totalFiles = audioGroups.reduce(0) { $0 + $1.files.count }
        let totalBytes = audioGroups.reduce(Int64(0)) { $0 + ($1.size * Int64($1.files.count)) }
        audioLeftRangeLbl.stringValue = totalGroups == 0 ? "No similar audio groups" : "\(totalGroups) audio group\(totalGroups == 1 ? "" : "s")"
        audioEmptyStatsLbl.stringValue = "\(totalGroups) group\(totalGroups == 1 ? "" : "s")  |  \(totalFiles) track\(totalFiles == 1 ? "" : "s")  |  \(DSConstants.formatSize(totalBytes))"
        audioEmptyStateWrap.isHidden = false
        audioDetailWrap.isHidden = true
        if totalGroups > 0 { audioSearchDrawer.isHidden = true }
        audioTable.reloadData()
        audioCopiesTable.reloadData()
        updateAudioSelectionUI()
    }

    func refreshAudioGroupDetail() {
        guard let gi = selectedAudioGroupIdx, gi < audioGroups.count else {
            audioEmptyStateWrap.isHidden = false
            audioDetailWrap.isHidden = true
            return
        }
        let g = audioGroups[gi]
        let name = g.files.first?.name ?? "Audio Group"
        audioDetailHeaderLbl.stringValue = "\(name)  ·  \(g.files.count) tracks  ·  Reclaimable \(DSConstants.formatSize(g.reclaimableBytes))"
        audioEmptyStateWrap.isHidden = true
        audioDetailWrap.isHidden = false
        audioCopiesTable.reloadData()
        if !g.files.isEmpty {
            audioCopiesTable.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
    }

    func updateAudioSelectionUI() {
        let cnt = audioGroups.reduce(0) { $0 + $1.selectedCount }
        let bytes = audioGroups.reduce(Int64(0)) { $0 + $1.selectedBytes }
        audioSelectionBadge.stringValue = "\(cnt) selected (\(DSConstants.formatSize(bytes)))"
        audioReviewPillBtn.isEnabled = cnt > 0
        audioPlayBtn.isEnabled = !audioGroups.isEmpty
    }

    @objc func actionAudioSmartSelect() {
        for gi in 0..<audioGroups.count {
            let bestIdx = audioGroups[gi].files.enumerated().max(by: { $0.element.size < $1.element.size })?.offset ?? 0
            for fi in 0..<audioGroups[gi].files.count {
                audioGroups[gi].files[fi].selected = (fi != bestIdx)
            }
        }
        audioTable.reloadData()
        audioCopiesTable.reloadData()
        updateAudioSelectionUI()
    }

    @objc func actionToggleSelectedAudio() {
        guard let gi = selectedAudioGroupIdx, gi < audioGroups.count else { return }
        let fi = max(0, audioCopiesTable.selectedRow)
        guard fi < audioGroups[gi].files.count else { return }
        toggleAudioPlayback(path: audioGroups[gi].files[fi].path)
    }

    @objc func actionReviewRemoveAudio() {
        let sel = audioGroups.flatMap { $0.files.filter { $0.selected } }
        guard !sel.isEmpty else { showAlert("No Audio Selected", "Use checkboxes or Smart Select first."); return }
        let panel = DSReviewRemovePanel(files: sel, defaultMode: "trash") { [weak self] mode in
            guard let self = self else { return }
            let summary = self.actions.executeAction(mode: mode, groups: self.audioGroups, store: self.store)
            self.audioStatusLbl.stringValue = "Removed \(summary.succeeded) audio file(s), freed \(DSConstants.formatSize(summary.bytesReclaimed))."
            self.actionScanSimilarAudio()
        }
        window.beginSheet(panel)
    }

    // MARK: - Actions: Similar Folders

    func showFolderSmartMenu(from anchor: NSView) {
        let menu = NSMenu(title: "Similar Folders")
        let s1 = NSMenuItem(title: "Compare & Merge Selected Pair", action: #selector(actionCompareSelectedFolderPair), keyEquivalent: "")
        s1.target = self; menu.addItem(s1)
        menu.addItem(.separator())
        let s2 = NSMenuItem(title: "Trash Folder A", action: #selector(actionTrashSelectedFolderA), keyEquivalent: "")
        s2.target = self; menu.addItem(s2)
        let s3 = NSMenuItem(title: "Trash Folder B", action: #selector(actionTrashSelectedFolderB), keyEquivalent: "")
        s3.target = self; menu.addItem(s3)
        menu.addItem(.separator())
        let s4 = NSMenuItem(title: "Choose Parent Folder…", action: #selector(actionPickFolderScan), keyEquivalent: "")
        s4.target = self; menu.addItem(s4)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.height + 4), in: anchor)
    }

    @objc func actionPickFolderScan() {
        if let p = pickFolder(title: "Choose Parent Folder") { folderPathField.stringValue = p }
    }

    @objc func actionScanSimilarFolders() {
        let path = (folderPathField.stringValue as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: path) else { showAlert("Folder Not Found", "Select a valid parent folder."); return }
        let minSim = max(10, min(100, Int(folderMinSimField.stringValue) ?? 50))
        let settings = store.getSettings()
        folderSearchDrawer.isHidden = false
        folderStatusLbl.stringValue = "Analyzing subfolders (min overlap \(minSim)%)…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let pairs = self.engine.findSimilarFolders(roots: [path], settings: settings, minSimilarity: minSim)
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.similarFolders = pairs
                self.rebuildFolderRows()
                self.folderStatusLbl.stringValue = "Found \(pairs.count) overlapping folder pair(s)."
            }
        }
    }

    func rebuildFolderRows() {
        selectedFolderPairIdx = nil
        let totalPairs = similarFolders.count
        let totalShared = similarFolders.reduce(0) { $0 + $1.sharedFiles }
        let totalBytes = similarFolders.reduce(Int64(0)) { $0 + $1.reclaimableBytes }
        folderLeftRangeLbl.stringValue = totalPairs == 0 ? "No similar folder pairs" : "\(totalPairs) folder pair\(totalPairs == 1 ? "" : "s")"
        folderEmptyStatsLbl.stringValue = "\(totalPairs) pair\(totalPairs == 1 ? "" : "s")  |  \(totalShared) shared files  |  \(DSConstants.formatSize(totalBytes))"
        folderEmptyStateWrap.isHidden = false
        folderDetailWrap.isHidden = true
        folderReviewPillBtn.isEnabled = false
        if totalPairs > 0 { folderSearchDrawer.isHidden = true }
        folderTable.reloadData()
    }

    func refreshFolderPairDetail() {
        guard let idx = selectedFolderPairIdx, idx < similarFolders.count else {
            folderEmptyStateWrap.isHidden = false
            folderDetailWrap.isHidden = true
            folderReviewPillBtn.isEnabled = false
            return
        }
        let p = similarFolders[idx]
        let nameA = (p.folderA as NSString).lastPathComponent
        let nameB = (p.folderB as NSString).lastPathComponent
        folderDetailHeaderLbl.stringValue = "\(nameA)  ↔  \(nameB)  (\(p.similarityPercent)% Overlap)"
        folderDetailInfoLbl.stringValue = """
        Folder A: \((p.folderA as NSString).abbreviatingWithTildeInPath)
        Folder B: \((p.folderB as NSString).abbreviatingWithTildeInPath)

        Shared Identical Files: \(p.sharedFiles)
        Reclaimable Space:      \(DSConstants.formatSize(p.reclaimableBytes))
        Overlap Similarity:     \(p.similarityPercent)%
        """
        folderEmptyStateWrap.isHidden = true
        folderDetailWrap.isHidden = false
        folderReviewPillBtn.isEnabled = true
    }

    @objc func actionCompareSelectedFolderPair() {
        guard let r = selectedFolderPairIdx, r >= 0 && r < similarFolders.count else { return }
        let pair = similarFolders[r]
        cmpAField.stringValue = pair.folderA
        cmpBField.stringValue = pair.folderB
        switchToView("compare_results")
        actionRunCompare()
    }

    @objc func actionTrashSelectedFolderA() { trashSelectedFolder(useFolderA: true) }
    @objc func actionTrashSelectedFolderB() { trashSelectedFolder(useFolderA: false) }

    func trashSelectedFolder(useFolderA: Bool) {
        guard let r = selectedFolderPairIdx, r >= 0 && r < similarFolders.count else { return }
        let pair = similarFolders[r]
        let targetPath = useFolderA ? pair.folderA : pair.folderB
        let a = NSAlert()
        a.messageText = "Move Folder to Trash?"
        a.informativeText = "Move \(targetPath) to macOS Trash? You can restore it anytime from History & Restore."
        a.addButton(withTitle: "Move to Trash")
        a.addButton(withTitle: "Cancel")
        if a.runModal() == .alertFirstButtonReturn {
            switch actions.trashFolder(path: targetPath, store: store) {
            case .success:
                similarFolders.remove(at: r)
                rebuildFolderRows()
                folderStatusLbl.stringValue = "Moved folder to Trash."
            case .failure(let err):
                showAlert("Trash Failed", err.localizedDescription)
            }
        }
    }

    // MARK: - Actions: Merge Folders & Multi-Folder Intersection

    @objc func actionPickCompareA() { if let p = pickFolder(title: "Choose Folder A") { cmpAField.stringValue = p } }
    @objc func actionPickCompareB() { if let p = pickFolder(title: "Choose Folder B") { cmpBField.stringValue = p } }
    @objc func actionPickMultiTarget() { if let p = pickFolder(title: "Choose Master Target Folder") { multiTargetField.stringValue = p } }

    @objc func actionAddMultiSource() {
        if let p = pickFolder(title: "Add Source Folder") {
            let cur = multiFoldersText.string.trimmingCharacters(in: .whitespacesAndNewlines)
            multiFoldersText.string = cur.isEmpty ? p : cur + "\n" + p
        }
    }

    func currentMergePolicy() -> String {
        let map = ["keep_newest", "keep_largest", "skip_existing", "rename_conflicts"]
        let idx = mergePolicyPopup.indexOfSelectedItem
        return (idx >= 0 && idx < map.count) ? map[idx] : "keep_newest"
    }

    @objc func actionRunCompare() {
        let a = (cmpAField.stringValue as NSString).expandingTildeInPath
        let b = (cmpBField.stringValue as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: a), FileManager.default.fileExists(atPath: b) else {
            showAlert("Select Both Folders", "Please choose valid Folder A and Folder B paths.")
            return
        }
        cmpStatusLbl.stringValue = "Comparing folders…"
        let settings = store.getSettings()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let res = self.engine.compareFolders(folderA: a, folderB: b, settings: settings)
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.compareResult = res
                self.compareDisplayMode = 0
                self.cmpModeSeg.selectedSegment = 0
                self.cmpStatusLbl.stringValue = "Different: \(res.differentContent.count) · Unique A: \(res.uniqueToA.count) · Unique B: \(res.uniqueToB.count) · Identical: \(res.identicalInBoth.count)"
                self.cmpTable.reloadData()
            }
        }
    }

    @objc func actionDryMergeTwo() { runTwoFolderMerge(dryRun: true) }
    @objc func actionRunMergeTwo() { runTwoFolderMerge(dryRun: false) }

    func runTwoFolderMerge(dryRun: Bool) {
        let a = (cmpAField.stringValue as NSString).expandingTildeInPath
        let b = (cmpBField.stringValue as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: a), !b.isEmpty else {
            showAlert("Missing Paths", "Please enter Folder A (Source) and Folder B (Target).")
            return
        }
        let policy = currentMergePolicy()
        let move = (mergeMoveChk.state == .on)
        if !dryRun {
            let aAlert = NSAlert()
            aAlert.messageText = "Confirm Folder Merge?"
            aAlert.informativeText = "Merge files from\n\(a)\ninto\n\(b)\nPolicy: \(policy) · Mode: \(move ? "Move" : "Copy")"
            aAlert.addButton(withTitle: "Merge Now")
            aAlert.addButton(withTitle: "Cancel")
            guard aAlert.runModal() == .alertFirstButtonReturn else { return }
        }
        let settings = store.getSettings()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let sum = self.actions.mergeFolders(source: a, target: b, policy: policy, moveFiles: move, dryRun: dryRun, settings: settings, store: self.store)
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.mergePreviewSummary = sum
                self.compareDisplayMode = 5
                self.cmpModeSeg.selectedSegment = 5
                self.cmpStatusLbl.stringValue = "\(dryRun ? "Dry Run" : "Merged"): Copy \(sum.copied), Move \(sum.moved), Rename \(sum.renamed), Skip \(sum.skipped) (\(DSConstants.formatSize(sum.bytesTransferred)))"
                self.cmpTable.reloadData()
            }
        }
    }

    @objc func actionRunIntersection() {
        let lines = multiFoldersText.string.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard lines.count >= 2 else { showAlert("Need 2+ Folders", "Enter at least 2 folder paths (one per line) to find their intersection."); return }
        cmpStatusLbl.stringValue = "Computing folder intersection…"
        let settings = store.getSettings()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let items = self.engine.foldersIntersection(folders: lines, settings: settings)
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.intersectionResults = items
                self.compareDisplayMode = 4
                self.cmpModeSeg.selectedSegment = 4
                self.cmpStatusLbl.stringValue = "Found \(items.count) file(s) common across all \(lines.count) folders."
                self.cmpTable.reloadData()
            }
        }
    }

    @objc func actionDryMultiMerge() { runMultiMerge(dryRun: true) }
    @objc func actionRunMultiMerge() { runMultiMerge(dryRun: false) }

    func runMultiMerge(dryRun: Bool) {
        let lines = multiFoldersText.string.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let target = multiTargetField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard lines.count >= 2, !target.isEmpty else {
            showAlert("Missing Multi-Merge Inputs", "Add at least 2 source folders and a Master Target Folder.")
            return
        }
        let policy = currentMergePolicy()
        let move = (mergeMoveChk.state == .on)
        if !dryRun {
            let aAlert = NSAlert()
            aAlert.messageText = "Confirm Multi-Folder Merge?"
            aAlert.informativeText = "Merge \(lines.count) source folders into master target:\n\(target)\nPolicy: \(policy) · Mode: \(move ? "Move" : "Copy")"
            aAlert.addButton(withTitle: "Merge All")
            aAlert.addButton(withTitle: "Cancel")
            guard aAlert.runModal() == .alertFirstButtonReturn else { return }
        }
        let settings = store.getSettings()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let sum = self.actions.mergeMultipleFolders(sources: lines, target: target, policy: policy, moveFiles: move, dryRun: dryRun, settings: settings, store: self.store)
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.mergePreviewSummary = sum
                self.compareDisplayMode = 5
                self.cmpModeSeg.selectedSegment = 5
                self.cmpStatusLbl.stringValue = "\(dryRun ? "Multi-Merge Dry Run" : "Multi-Merge Complete"): Copy \(sum.copied), Move \(sum.moved), Rename \(sum.renamed), Skip \(sum.skipped)"
                self.cmpTable.reloadData()
            }
        }
    }

    @objc func onCompareModeChanged() {
        compareDisplayMode = cmpModeSeg.selectedSegment
        cmpTable.reloadData()
    }

    @objc func actionViewSelectedTextDiff() {
        guard compareDisplayMode == 0, let res = compareResult else {
            showAlert("Select a Modified File", "Switch to the 'Different' tab and select a modified text file to view its line-by-line diff.")
            return
        }
        let r = cmpTable.selectedRow
        guard r >= 0 && r < res.differentContent.count else {
            showAlert("No Row Selected", "Select a modified file row first.")
            return
        }
        let item = res.differentContent[r]
        let diffLines = DSScanEngine.diffTextFiles(pathA: item.pathA, pathB: item.pathB)
        let panel = DSTextDiffPanel(relPath: item.relPath, lines: diffLines)
        window.beginSheet(panel)
    }

    // MARK: - Actions: History & Restore

    func refreshHistory() {
        historyRecords = store.listHistory()
        historyTable.reloadData()
        historyStatusLbl.stringValue = "\(historyRecords.count) history record(s)."
    }

    @objc func actionRefreshHistory() { refreshHistory() }

    @objc func actionClearHistory() {
        store.clearHistory()
        refreshHistory()
    }

    @objc func actionRestoreSelectedFile() {
        let r = historyTable.selectedRow
        guard r >= 0 && r < historyRecords.count else { return }
        switch actions.restoreHistoryRecord(historyRecords[r], store: store) {
        case .success(let path):
            refreshHistory()
            showToast("✓ Restored to \((path as NSString).lastPathComponent)")
        case .failure(let err):
            showAlert("Restore Failed", err.localizedDescription)
        }
    }

    @objc func actionRestoreSelectedBatch() {
        let r = historyTable.selectedRow
        guard r >= 0 && r < historyRecords.count else { return }
        let bid = historyRecords[r].batchId
        guard !bid.isEmpty else { actionRestoreSelectedFile(); return }
        let res = actions.restoreBatch(batchId: bid, store: store)
        refreshHistory()
        showAlert("Batch Restore Complete", "Restored \(res.restored) file(s), \(res.failed) skipped/failed.")
    }

    // MARK: - Actions: 4-Tab Preferences

    @objc func onPrefTabChanged() {
        let idx = prefTabSeg.selectedSegment
        for (i, pane) in prefPanes.enumerated() {
            pane.isHidden = (i != idx)
        }
    }

    func syncPreferencesUI() {
        let s = store.getSettings()
        prefMinSizeField.stringValue = "\(s.minSizeBytes)"
        prefMaxSizeField.stringValue = "\(s.maxSizeBytes)"
        prefWorkersField.stringValue = "\(s.workers)"
        prefHiddenChk.state = s.includeHidden ? .on : .off
        prefSymlinksChk.state = s.followSymlinks ? .on : .off

        let rules = ["keep_newest", "keep_oldest", "keep_shortest_path", "keep_longest_path", "keep_shortest_name"]
        prefAutoRulePopup.selectItem(at: rules.firstIndex(of: s.defaultAutoSelectRule) ?? 0)
        prefPriorityChainField.stringValue = s.priorityChain.joined(separator: ", ")

        let modes = ["trash", "hardlink", "move", "delete"]
        prefDeleteModePopup.selectItem(at: modes.firstIndex(of: s.defaultDeleteMode) ?? 0)
        prefAllowAllChk.state = s.allowRemoveAllCopies ? .on : .off

        prefProtectedField.stringValue = s.protectedDirs.joined(separator: ", ")
        prefExcludeField.stringValue = s.excludeDirs.joined(separator: ", ")
    }

    @objc func actionSavePreferences() {
        let rules = ["keep_newest", "keep_oldest", "keep_shortest_path", "keep_longest_path", "keep_shortest_name"]
        let modes = ["trash", "hardlink", "move", "delete"]
        store.updateSettings { s in
            s.minSizeBytes = max(0, Int64(self.prefMinSizeField.stringValue) ?? 1)
            s.maxSizeBytes = max(0, Int64(self.prefMaxSizeField.stringValue) ?? 0)
            s.workers = max(1, min(16, Int(self.prefWorkersField.stringValue) ?? 4))
            s.includeHidden = (self.prefHiddenChk.state == .on)
            s.followSymlinks = (self.prefSymlinksChk.state == .on)
            let rIdx = self.prefAutoRulePopup.indexOfSelectedItem
            s.defaultAutoSelectRule = (rIdx >= 0 && rIdx < rules.count) ? rules[rIdx] : "keep_newest"
            s.priorityChain = self.prefPriorityChainField.stringValue
                .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let mIdx = self.prefDeleteModePopup.indexOfSelectedItem
            s.defaultDeleteMode = (mIdx >= 0 && mIdx < modes.count) ? modes[mIdx] : "trash"
            s.allowRemoveAllCopies = (self.prefAllowAllChk.state == .on)
            s.protectedDirs = self.prefProtectedField.stringValue
                .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            s.excludeDirs = self.prefExcludeField.stringValue
                .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        showToast("✓ Preferences saved")
    }

    @objc func actionResetPreferences() {
        store.resetSettings()
        syncPreferencesUI()
    }

    @objc func actionToggleDarkMode() {
        applyAppearance(isDark: !isDarkMode, persist: true)
        showToast(isDarkMode ? "🌙 Dark Mode enabled" : "☀️ Light Mode enabled")
    }

    func applyAppearance(isDark: Bool, persist: Bool) {
        isDarkMode = isDark
        theme = DSTheme.forName(isDark ? "dark" : "light")
        let app = NSAppearance(named: isDark ? .darkAqua : .aqua)
        NSApp.appearance = app
        window.appearance = app
        themeToggleBtn.title = isDark ? "☀️ Light Mode" : "🌙 Dark Mode"
        ovDropZone.needsDisplay = true
        ovDonutChart.needsDisplay = true
        ovBarChart.needsDisplay = true
        if persist {
            store.updateSettings { s in s.theme = isDark ? "dark" : "light" }
        }
    }

    @objc func actionOpenPrefs() { switchToView("preferences") }

    @objc func actionAbout() {
        let a = NSAlert()
        a.icon = DSImageIO.shared.loadAppIcon(size: NSSize(width: 64, height: 64))
        a.messageText = "\(DSConstants.appName) \(DSConstants.appVersion)"
        a.informativeText = """
        Pure Native Apple Swift + AppKit + ImageIO + CryptoKit
        Zero External Dependencies · Universal (Apple Silicon + Intel)

        Includes Find Duplicates (Drop-Zone + Pie/Bar Overview), Duplicate Files (Smart Heaps & Quick Look),
        Similar Photos (dHash + Side-by-Side Compare), Similar Audio (Inline Playback), Similar Folders,
        Merge Folders (Diff, Intersection & Multi-Folder Merge), History & Batch Restore, and 4-Tab Preferences.
        """
        a.runModal()
    }

    @objc func quitCleanly() {
        activeSound?.stop()
        engine.cancel()
        NSApp.terminate(nil)
    }

    func windowWillClose(_ notification: Notification) {
        quitCleanly()
    }

    // MARK: - Checkbox Toggles

    @objc func onDupCheckboxToggled(_ sender: NSButton) {
        let fi = sender.tag
        guard let gi = selectedDupGroupIdx, var res = currentScanResult,
              gi < res.groups.count, fi >= 0, fi < res.groups[gi].files.count else { return }
        res.groups[gi].files[fi].selected = (sender.state == .on)
        currentScanResult = res
        updateDupSelectionUI()
        dupCopiesTable.reloadData(forRowIndexes: IndexSet(integer: fi), columnIndexes: IndexSet(0..<dupCopiesTable.numberOfColumns))
        if let leftRow = filteredDupGroupIndices.firstIndex(of: gi) {
            dupTable.reloadData(forRowIndexes: IndexSet(integer: leftRow), columnIndexes: IndexSet(integer: 0))
        }
        updatePreviewForCurrentCopy()
    }

    @objc func onPhotoCheckboxToggled(_ sender: NSButton) {
        let fi = sender.tag
        guard let gi = selectedPhotoGroupIdx, gi < photoGroups.count, fi >= 0, fi < photoGroups[gi].files.count else { return }
        photoGroups[gi].files[fi].selected = (sender.state == .on)
        photoCopiesTable.reloadData(forRowIndexes: IndexSet(integer: fi), columnIndexes: IndexSet(0..<photoCopiesTable.numberOfColumns))
        photoTable.reloadData(forRowIndexes: IndexSet(integer: gi), columnIndexes: IndexSet(integer: 0))
        updatePhotoSelectionUI()
    }

    @objc func onAudioCheckboxToggled(_ sender: NSButton) {
        let fi = sender.tag
        guard let gi = selectedAudioGroupIdx, gi < audioGroups.count, fi >= 0, fi < audioGroups[gi].files.count else { return }
        audioGroups[gi].files[fi].selected = (sender.state == .on)
        audioCopiesTable.reloadData(forRowIndexes: IndexSet(integer: fi), columnIndexes: IndexSet(0..<audioCopiesTable.numberOfColumns))
        audioTable.reloadData(forRowIndexes: IndexSet(integer: gi), columnIndexes: IndexSet(integer: 0))
        updateAudioSelectionUI()
    }
}

// MARK: - NSTableViewDataSource & NSTableViewDelegate

extension DupSweepMainController: NSTableViewDataSource, NSTableViewDelegate {

    func numberOfRows(in tableView: NSTableView) -> Int {
        switch tableView.tag {
        case 1: return filteredDupGroupIndices.count
        case 7:
            guard let gi = selectedDupGroupIdx, let res = currentScanResult, gi < res.groups.count else { return 0 }
            return res.groups[gi].files.count
        case 2: return photoGroups.count
        case 8:
            guard let gi = selectedPhotoGroupIdx, gi < photoGroups.count else { return 0 }
            return photoGroups[gi].files.count
        case 3: return audioGroups.count
        case 9:
            guard let gi = selectedAudioGroupIdx, gi < audioGroups.count else { return 0 }
            return audioGroups[gi].files.count
        case 4: return similarFolders.count
        case 5:
            switch compareDisplayMode {
            case 0: return compareResult?.differentContent.count ?? 0
            case 1: return compareResult?.uniqueToA.count ?? 0
            case 2: return compareResult?.uniqueToB.count ?? 0
            case 3: return compareResult?.identicalInBoth.count ?? 0
            case 4: return intersectionResults.count
            case 5: return mergePreviewSummary?.items.count ?? 0
            default: return 0
            }
        case 6: return historyRecords.count
        default: return 0
        }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let colId = tableColumn?.identifier.rawValue ?? ""

        // Table 1: Left Master Duplicate Group Cards (Matches Nektony Screenshot)
        if tableView.tag == 1, row < filteredDupGroupIndices.count, let res = currentScanResult {
            let gi = filteredDupGroupIndices[row]
            guard gi < res.groups.count else { return nil }
            let g = res.groups[gi]
            let first = g.files.first
            let isSel = (selectedDupGroupIdx == gi)

            let card = DSThemedView(
                bg: isSel ? DSColors.cardAccentBg : DSColors.cardBg,
                border: isSel ? DSColors.accentBlue : DSColors.border,
                radius: 10,
                borderWidth: isSel ? 1.5 : 1
            )

            let iconView = NSImageView()
            if let p = first?.path {
                iconView.image = NSWorkspace.shared.icon(forFile: p)
            }
            iconView.imageScaling = .scaleProportionallyUpOrDown
            iconView.translatesAutoresizingMaskIntoConstraints = false

            let nameLbl = NSTextField(labelWithString: first?.name ?? "Group")
            nameLbl.font = .systemFont(ofSize: 13.5, weight: .medium)
            nameLbl.textColor = DSColors.textPrimary
            nameLbl.lineBreakMode = .byTruncatingMiddle
            nameLbl.translatesAutoresizingMaskIntoConstraints = false

            let selCount = g.selectedCount
            let subLbl = NSTextField(labelWithString: selCount > 0 ? "\(selCount) marked for removal" : g.category)
            subLbl.font = .systemFont(ofSize: 10.5, weight: selCount > 0 ? .semibold : .regular)
            subLbl.textColor = selCount > 0 ? DSColors.accentBlue : DSColors.textSecondary
            subLbl.translatesAutoresizingMaskIntoConstraints = false

            let countBox = DSThemedView(bg: DSColors.windowBg, border: DSColors.border, radius: 5, borderWidth: 1)
            countBox.translatesAutoresizingMaskIntoConstraints = false
            let countLbl = NSTextField(labelWithString: "\(g.files.count)")
            countLbl.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
            countLbl.textColor = DSColors.textPrimary
            countLbl.alignment = .center
            countLbl.translatesAutoresizingMaskIntoConstraints = false
            countBox.addSubview(countLbl)

            let totalSz = g.size * Int64(g.files.count)
            let sizeLbl = NSTextField(labelWithString: DSConstants.formatSize(totalSz))
            sizeLbl.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
            sizeLbl.textColor = DSColors.textSecondary
            sizeLbl.alignment = .right
            sizeLbl.translatesAutoresizingMaskIntoConstraints = false

            [iconView, nameLbl, subLbl, countBox, sizeLbl].forEach { card.addSubview($0) }
            NSLayoutConstraint.activate([
                iconView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
                iconView.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                iconView.widthAnchor.constraint(equalToConstant: 32),
                iconView.heightAnchor.constraint(equalToConstant: 32),

                nameLbl.topAnchor.constraint(equalTo: card.topAnchor, constant: 11),
                nameLbl.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
                nameLbl.trailingAnchor.constraint(lessThanOrEqualTo: countBox.leadingAnchor, constant: -8),

                subLbl.topAnchor.constraint(equalTo: nameLbl.bottomAnchor, constant: 2),
                subLbl.leadingAnchor.constraint(equalTo: nameLbl.leadingAnchor),
                subLbl.trailingAnchor.constraint(lessThanOrEqualTo: countBox.leadingAnchor, constant: -8),

                sizeLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
                sizeLbl.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                sizeLbl.widthAnchor.constraint(greaterThanOrEqualToConstant: 56),

                countBox.trailingAnchor.constraint(equalTo: sizeLbl.leadingAnchor, constant: -10),
                countBox.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                countBox.heightAnchor.constraint(equalToConstant: 22),
                countBox.widthAnchor.constraint(greaterThanOrEqualToConstant: 24),

                countLbl.centerXAnchor.constraint(equalTo: countBox.centerXAnchor),
                countLbl.centerYAnchor.constraint(equalTo: countBox.centerYAnchor),
                countLbl.leadingAnchor.constraint(greaterThanOrEqualTo: countBox.leadingAnchor, constant: 5),
                countLbl.trailingAnchor.constraint(lessThanOrEqualTo: countBox.trailingAnchor, constant: -5)
            ])
            return card
        }

        // Table 7: Right Detail Copies List for Selected Group
        if tableView.tag == 7, let gi = selectedDupGroupIdx, let res = currentScanResult,
           gi < res.groups.count, row < res.groups[gi].files.count {
            let f = res.groups[gi].files[row]
            if colId == "sel" {
                let chk = NSButton(checkboxWithTitle: f.selected ? "" : "★", target: self, action: #selector(onDupCheckboxToggled(_:)))
                chk.tag = row
                chk.state = f.selected ? .on : .off
                return chk
            }
            let text: String
            switch colId {
            case "name": text = (f.isProtected ? "🛡 " : "") + f.name
            case "path": text = (f.dirPath as NSString).abbreviatingWithTildeInPath
            case "date": text = DSConstants.formatDate(f.mtime)
            case "size": text = DSConstants.formatSize(f.size)
            default: text = ""
            }
            return makeCellLabel(text)
        }

        // Table 2: Left Master Similar Photo Group Cards
        if tableView.tag == 2, row < photoGroups.count {
            let g = photoGroups[row]
            let first = g.files.first
            let isSel = (selectedPhotoGroupIdx == row)
            let card = DSThemedView(
                bg: isSel ? DSColors.cardAccentBg : DSColors.cardBg,
                border: isSel ? DSColors.accentBlue : DSColors.border,
                radius: 10,
                borderWidth: isSel ? 1.5 : 1
            )
            let iconView = NSImageView()
            if let p = first?.path {
                iconView.image = NSWorkspace.shared.icon(forFile: p)
                DSImageIO.shared.loadThumbnailAsync(path: p, maxPixel: 72) { [weak iconView] img in
                    if let img = img { iconView?.image = img }
                }
            }
            iconView.imageScaling = .scaleProportionallyUpOrDown
            iconView.wantsLayer = true; iconView.layer?.cornerRadius = 6; iconView.layer?.masksToBounds = true
            iconView.translatesAutoresizingMaskIntoConstraints = false

            let nameLbl = NSTextField(labelWithString: first?.name ?? "Photo Group")
            nameLbl.font = .systemFont(ofSize: 13.5, weight: .medium); nameLbl.textColor = DSColors.textPrimary
            nameLbl.lineBreakMode = .byTruncatingMiddle; nameLbl.translatesAutoresizingMaskIntoConstraints = false

            let selC = g.selectedCount
            let subLbl = NSTextField(labelWithString: selC > 0 ? "\(selC) marked for removal" : "Similar Photos")
            subLbl.font = .systemFont(ofSize: 10.5, weight: selC > 0 ? .semibold : .regular)
            subLbl.textColor = selC > 0 ? DSColors.accentBlue : DSColors.textSecondary
            subLbl.translatesAutoresizingMaskIntoConstraints = false

            let countBox = DSThemedView(bg: DSColors.windowBg, border: DSColors.border, radius: 5, borderWidth: 1)
            countBox.translatesAutoresizingMaskIntoConstraints = false
            let countLbl = NSTextField(labelWithString: "\(g.files.count)")
            countLbl.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold); countLbl.textColor = DSColors.textPrimary
            countLbl.alignment = .center; countLbl.translatesAutoresizingMaskIntoConstraints = false
            countBox.addSubview(countLbl)

            let sizeLbl = NSTextField(labelWithString: DSConstants.formatSize(g.size * Int64(g.files.count)))
            sizeLbl.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .medium); sizeLbl.textColor = DSColors.textSecondary
            sizeLbl.alignment = .right; sizeLbl.translatesAutoresizingMaskIntoConstraints = false

            [iconView, nameLbl, subLbl, countBox, sizeLbl].forEach { card.addSubview($0) }
            NSLayoutConstraint.activate([
                iconView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
                iconView.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                iconView.widthAnchor.constraint(equalToConstant: 36), iconView.heightAnchor.constraint(equalToConstant: 36),
                nameLbl.topAnchor.constraint(equalTo: card.topAnchor, constant: 11),
                nameLbl.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
                nameLbl.trailingAnchor.constraint(lessThanOrEqualTo: countBox.leadingAnchor, constant: -8),
                subLbl.topAnchor.constraint(equalTo: nameLbl.bottomAnchor, constant: 2),
                subLbl.leadingAnchor.constraint(equalTo: nameLbl.leadingAnchor),
                sizeLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
                sizeLbl.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                sizeLbl.widthAnchor.constraint(greaterThanOrEqualToConstant: 56),
                countBox.trailingAnchor.constraint(equalTo: sizeLbl.leadingAnchor, constant: -10),
                countBox.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                countBox.heightAnchor.constraint(equalToConstant: 22), countBox.widthAnchor.constraint(greaterThanOrEqualToConstant: 24),
                countLbl.centerXAnchor.constraint(equalTo: countBox.centerXAnchor), countLbl.centerYAnchor.constraint(equalTo: countBox.centerYAnchor),
                countLbl.leadingAnchor.constraint(greaterThanOrEqualTo: countBox.leadingAnchor, constant: 5),
                countLbl.trailingAnchor.constraint(lessThanOrEqualTo: countBox.trailingAnchor, constant: -5)
            ])
            return card
        }

        // Table 8: Right Detail Copies for Selected Photo Group
        if tableView.tag == 8, let gi = selectedPhotoGroupIdx, gi < photoGroups.count, row < photoGroups[gi].files.count {
            let f = photoGroups[gi].files[row]
            if colId == "sel" {
                let chk = NSButton(checkboxWithTitle: f.selected ? "" : "★", target: self, action: #selector(onPhotoCheckboxToggled(_:)))
                chk.tag = row; chk.state = f.selected ? .on : .off
                return chk
            }
            if colId == "thumb" {
                let iv = NSImageView()
                iv.imageScaling = .scaleProportionallyUpOrDown
                iv.image = NSWorkspace.shared.icon(forFile: f.path)
                DSImageIO.shared.loadThumbnailAsync(path: f.path, maxPixel: 80) { [weak iv] img in
                    if let img = img { iv?.image = img }
                }
                return iv
            }
            let txt: String
            switch colId {
            case "name": txt = f.name
            case "sim": txt = "\(f.similarity)%"
            case "dims": txt = f.dimensions
            case "size": txt = DSConstants.formatSize(f.size)
            case "path": txt = (f.dirPath as NSString).abbreviatingWithTildeInPath
            default: txt = ""
            }
            return makeCellLabel(txt)
        }

        // Table 3: Left Master Similar Audio Group Cards
        if tableView.tag == 3, row < audioGroups.count {
            let g = audioGroups[row]
            let first = g.files.first
            let isSel = (selectedAudioGroupIdx == row)
            let card = DSThemedView(
                bg: isSel ? DSColors.cardAccentBg : DSColors.cardBg,
                border: isSel ? DSColors.accentBlue : DSColors.border,
                radius: 10,
                borderWidth: isSel ? 1.5 : 1
            )
            let iconView = NSImageView()
            if let p = first?.path { iconView.image = NSWorkspace.shared.icon(forFile: p) }
            iconView.imageScaling = .scaleProportionallyUpOrDown
            iconView.translatesAutoresizingMaskIntoConstraints = false

            let nameLbl = NSTextField(labelWithString: first?.name ?? "Audio Group")
            nameLbl.font = .systemFont(ofSize: 13.5, weight: .medium); nameLbl.textColor = DSColors.textPrimary
            nameLbl.lineBreakMode = .byTruncatingMiddle; nameLbl.translatesAutoresizingMaskIntoConstraints = false

            let selC = g.selectedCount
            let subLbl = NSTextField(labelWithString: selC > 0 ? "\(selC) marked for removal" : "Similar Audio")
            subLbl.font = .systemFont(ofSize: 10.5, weight: selC > 0 ? .semibold : .regular)
            subLbl.textColor = selC > 0 ? DSColors.accentBlue : DSColors.textSecondary
            subLbl.translatesAutoresizingMaskIntoConstraints = false

            let countBox = DSThemedView(bg: DSColors.windowBg, border: DSColors.border, radius: 5, borderWidth: 1)
            countBox.translatesAutoresizingMaskIntoConstraints = false
            let countLbl = NSTextField(labelWithString: "\(g.files.count)")
            countLbl.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold); countLbl.textColor = DSColors.textPrimary
            countLbl.alignment = .center; countLbl.translatesAutoresizingMaskIntoConstraints = false
            countBox.addSubview(countLbl)

            let sizeLbl = NSTextField(labelWithString: DSConstants.formatSize(g.size * Int64(g.files.count)))
            sizeLbl.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .medium); sizeLbl.textColor = DSColors.textSecondary
            sizeLbl.alignment = .right; sizeLbl.translatesAutoresizingMaskIntoConstraints = false

            [iconView, nameLbl, subLbl, countBox, sizeLbl].forEach { card.addSubview($0) }
            NSLayoutConstraint.activate([
                iconView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
                iconView.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                iconView.widthAnchor.constraint(equalToConstant: 32), iconView.heightAnchor.constraint(equalToConstant: 32),
                nameLbl.topAnchor.constraint(equalTo: card.topAnchor, constant: 11),
                nameLbl.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
                nameLbl.trailingAnchor.constraint(lessThanOrEqualTo: countBox.leadingAnchor, constant: -8),
                subLbl.topAnchor.constraint(equalTo: nameLbl.bottomAnchor, constant: 2),
                subLbl.leadingAnchor.constraint(equalTo: nameLbl.leadingAnchor),
                sizeLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
                sizeLbl.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                sizeLbl.widthAnchor.constraint(greaterThanOrEqualToConstant: 56),
                countBox.trailingAnchor.constraint(equalTo: sizeLbl.leadingAnchor, constant: -10),
                countBox.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                countBox.heightAnchor.constraint(equalToConstant: 22), countBox.widthAnchor.constraint(greaterThanOrEqualToConstant: 24),
                countLbl.centerXAnchor.constraint(equalTo: countBox.centerXAnchor), countLbl.centerYAnchor.constraint(equalTo: countBox.centerYAnchor),
                countLbl.leadingAnchor.constraint(greaterThanOrEqualTo: countBox.leadingAnchor, constant: 5),
                countLbl.trailingAnchor.constraint(lessThanOrEqualTo: countBox.trailingAnchor, constant: -5)
            ])
            return card
        }

        // Table 9: Right Detail Copies for Selected Audio Group
        if tableView.tag == 9, let gi = selectedAudioGroupIdx, gi < audioGroups.count, row < audioGroups[gi].files.count {
            let f = audioGroups[gi].files[row]
            if colId == "sel" {
                let chk = NSButton(checkboxWithTitle: f.selected ? "" : "★", target: self, action: #selector(onAudioCheckboxToggled(_:)))
                chk.tag = row; chk.state = f.selected ? .on : .off
                return chk
            }
            let txt: String
            switch colId {
            case "name": txt = "♪ " + f.name
            case "sim": txt = "\(f.similarity)%"
            case "size": txt = DSConstants.formatSize(f.size)
            case "path": txt = (f.dirPath as NSString).abbreviatingWithTildeInPath
            default: txt = ""
            }
            return makeCellLabel(txt)
        }

        // Table 4: Left Master Similar Folder Pair Cards
        if tableView.tag == 4, row < similarFolders.count {
            let p = similarFolders[row]
            let isSel = (selectedFolderPairIdx == row)
            let card = DSThemedView(
                bg: isSel ? DSColors.cardAccentBg : DSColors.cardBg,
                border: isSel ? DSColors.accentBlue : DSColors.border,
                radius: 10,
                borderWidth: isSel ? 1.5 : 1
            )
            let iconView = NSImageView()
            iconView.image = NSWorkspace.shared.icon(forFile: p.folderA)
            iconView.imageScaling = .scaleProportionallyUpOrDown
            iconView.translatesAutoresizingMaskIntoConstraints = false

            let nameA = (p.folderA as NSString).lastPathComponent
            let nameB = (p.folderB as NSString).lastPathComponent
            let nameLbl = NSTextField(labelWithString: "\(nameA) ↔ \(nameB)")
            nameLbl.font = .systemFont(ofSize: 13, weight: .medium); nameLbl.textColor = DSColors.textPrimary
            nameLbl.lineBreakMode = .byTruncatingMiddle; nameLbl.translatesAutoresizingMaskIntoConstraints = false

            let subLbl = NSTextField(labelWithString: "\(p.sharedFiles) shared files")
            subLbl.font = .systemFont(ofSize: 10.5); subLbl.textColor = DSColors.textSecondary
            subLbl.translatesAutoresizingMaskIntoConstraints = false

            let simBox = DSThemedView(bg: DSColors.windowBg, border: DSColors.border, radius: 5, borderWidth: 1)
            simBox.translatesAutoresizingMaskIntoConstraints = false
            let simLbl = NSTextField(labelWithString: "\(p.similarityPercent)%")
            simLbl.font = .monospacedDigitSystemFont(ofSize: 11, weight: .bold); simLbl.textColor = DSColors.accentBlue
            simLbl.alignment = .center; simLbl.translatesAutoresizingMaskIntoConstraints = false
            simBox.addSubview(simLbl)

            let sizeLbl = NSTextField(labelWithString: DSConstants.formatSize(p.reclaimableBytes))
            sizeLbl.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium); sizeLbl.textColor = DSColors.textSecondary
            sizeLbl.alignment = .right; sizeLbl.translatesAutoresizingMaskIntoConstraints = false

            [iconView, nameLbl, subLbl, simBox, sizeLbl].forEach { card.addSubview($0) }
            NSLayoutConstraint.activate([
                iconView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
                iconView.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                iconView.widthAnchor.constraint(equalToConstant: 32), iconView.heightAnchor.constraint(equalToConstant: 32),
                nameLbl.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
                nameLbl.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
                nameLbl.trailingAnchor.constraint(lessThanOrEqualTo: simBox.leadingAnchor, constant: -8),
                subLbl.topAnchor.constraint(equalTo: nameLbl.bottomAnchor, constant: 2),
                subLbl.leadingAnchor.constraint(equalTo: nameLbl.leadingAnchor),
                sizeLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
                sizeLbl.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                sizeLbl.widthAnchor.constraint(greaterThanOrEqualToConstant: 54),
                simBox.trailingAnchor.constraint(equalTo: sizeLbl.leadingAnchor, constant: -8),
                simBox.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                simBox.heightAnchor.constraint(equalToConstant: 22), simBox.widthAnchor.constraint(greaterThanOrEqualToConstant: 38),
                simLbl.centerXAnchor.constraint(equalTo: simBox.centerXAnchor), simLbl.centerYAnchor.constraint(equalTo: simBox.centerYAnchor)
            ])
            return card
        }

        // Table 5: Compare / Intersection / Merge Plan
        if tableView.tag == 5 {
            var c1 = "", c2 = "", c3 = "", c4 = ""
            switch compareDisplayMode {
            case 0:
                if let res = compareResult, row < res.differentContent.count {
                    let it = res.differentContent[row]
                    c1 = it.relPath; c2 = "Modified (Diff Available)"
                    c3 = "\(DSConstants.formatSize(it.sizeA)) vs \(DSConstants.formatSize(it.sizeB))"
                    c4 = it.pathA
                }
            case 1:
                if let res = compareResult, row < res.uniqueToA.count {
                    let it = res.uniqueToA[row]
                    c1 = it.relPath; c2 = "Unique to A"; c3 = DSConstants.formatSize(it.size); c4 = it.path
                }
            case 2:
                if let res = compareResult, row < res.uniqueToB.count {
                    let it = res.uniqueToB[row]
                    c1 = it.relPath; c2 = "Unique to B"; c3 = DSConstants.formatSize(it.size); c4 = it.path
                }
            case 3:
                if let res = compareResult, row < res.identicalInBoth.count {
                    let it = res.identicalInBoth[row]
                    c1 = it.relPath; c2 = "Identical"; c3 = DSConstants.formatSize(it.size); c4 = it.pathA
                }
            case 4:
                if row < intersectionResults.count {
                    let it = intersectionResults[row]
                    c1 = it.fileName; c2 = "In all \(it.filesByFolder.count) folders"
                    c3 = DSConstants.formatSize(it.size); c4 = String(it.hash.prefix(16)) + "…"
                }
            case 5:
                if let sum = mergePreviewSummary, row < sum.items.count {
                    let it = sum.items[row]
                    c1 = it.relPath; c2 = "\(it.action.uppercased()): \(it.reason)"
                    c3 = DSConstants.formatSize(it.size); c4 = (it.destPath as NSString).abbreviatingWithTildeInPath
                }
            default: break
            }
            let txt = colId == "col1" ? c1 : (colId == "col2" ? c2 : (colId == "col3" ? c3 : c4))
            return makeCellLabel(txt)
        }

        // Table 6: History & Restore
        if tableView.tag == 6, row < historyRecords.count {
            let h = historyRecords[row]
            let txt: String
            switch colId {
            case "batch": txt = h.batchId.isEmpty ? "Single" : h.batchId
            case "date": txt = DSConstants.formatDate(h.timestamp)
            case "action": txt = h.action.uppercased()
            case "size": txt = DSConstants.formatSize(h.size)
            case "status": txt = h.restored ? "Restored" : "Active"
            case "orig": txt = (h.originalPath as NSString).abbreviatingWithTildeInPath
            default: txt = ""
            }
            return makeCellLabel(txt)
        }

        return nil
    }

    private func makeCellLabel(_ text: String) -> NSTextField {
        let tf = NSTextField(labelWithString: text)
        tf.font = .systemFont(ofSize: 12)
        tf.lineBreakMode = .byTruncatingMiddle
        return tf
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let tv = notification.object as? NSTableView else { return }
        if tv.tag == 1 {
            let r = dupTable.selectedRow
            if r >= 0 && r < filteredDupGroupIndices.count {
                let newGi = filteredDupGroupIndices[r]
                if selectedDupGroupIdx == newGi && !dupDetailWrap.isHidden { return }
                selectedDupGroupIdx = newGi
                dupTable.reloadData(forRowIndexes: IndexSet(0..<filteredDupGroupIndices.count), columnIndexes: IndexSet(integer: 0))
                refreshSelectedGroupDetail()
            } else {
                selectedDupGroupIdx = nil
                dupEmptyStateWrap.isHidden = false
                dupDetailWrap.isHidden = true
            }
            return
        }
        if tv.tag == 2 {
            let r = photoTable.selectedRow
            if r >= 0 && r < photoGroups.count {
                if selectedPhotoGroupIdx == r && !photoDetailWrap.isHidden { return }
                selectedPhotoGroupIdx = r
                photoTable.reloadData(forRowIndexes: IndexSet(0..<photoGroups.count), columnIndexes: IndexSet(integer: 0))
                refreshPhotoGroupDetail()
            } else {
                selectedPhotoGroupIdx = nil
                photoEmptyStateWrap.isHidden = false
                photoDetailWrap.isHidden = true
            }
            return
        }
        if tv.tag == 8 {
            let r = photoCopiesTable.selectedRow
            if let gi = selectedPhotoGroupIdx, gi < photoGroups.count, r >= 0, r < photoGroups[gi].files.count {
                let p = photoGroups[gi].files[r].path
                photoPreviewImg.image = NSWorkspace.shared.icon(forFile: p)
                DSImageIO.shared.loadThumbnailAsync(path: p, maxPixel: 480) { [weak self] img in
                    if let img = img { self?.photoPreviewImg.image = img }
                }
            }
            return
        }
        if tv.tag == 3 {
            let r = audioTable.selectedRow
            if r >= 0 && r < audioGroups.count {
                if selectedAudioGroupIdx == r && !audioDetailWrap.isHidden { return }
                selectedAudioGroupIdx = r
                audioTable.reloadData(forRowIndexes: IndexSet(0..<audioGroups.count), columnIndexes: IndexSet(integer: 0))
                refreshAudioGroupDetail()
            } else {
                selectedAudioGroupIdx = nil
                audioEmptyStateWrap.isHidden = false
                audioDetailWrap.isHidden = true
            }
            return
        }
        if tv.tag == 4 {
            let r = folderTable.selectedRow
            if r >= 0 && r < similarFolders.count {
                if selectedFolderPairIdx == r && !folderDetailWrap.isHidden { return }
                selectedFolderPairIdx = r
                folderTable.reloadData(forRowIndexes: IndexSet(0..<similarFolders.count), columnIndexes: IndexSet(integer: 0))
                refreshFolderPairDetail()
            } else {
                selectedFolderPairIdx = nil
                folderEmptyStateWrap.isHidden = false
                folderDetailWrap.isHidden = true
                folderReviewPillBtn.isEnabled = false
            }
            return
        }
        guard tv.tag == 7 else { return }
        updatePreviewForCurrentCopy()
    }

    func updatePreviewForCurrentCopy() {
        guard let f = selectedDupFile() else { return }

        previewReqId += 1
        let reqId = previewReqId
        let path = f.path
        let url = URL(fileURLWithPath: path)
        let ext = url.pathExtension.lowercased()

        // Instant metadata display (zero lag)
        dupPreviewMeta.stringValue = """
        Name: \(f.name)
        Category: \(f.category) · Size: \(DSConstants.formatSize(f.size))
        Modified: \(DSConstants.formatDate(f.mtime))
        Status: \(f.selected ? "Selected for Removal" : "Kept (★)")\(f.isProtected ? " · Protected" : "")
        Path: \(path)
        """

        if QLPreviewPanel.sharedPreviewPanelExists(), let panel = QLPreviewPanel.shared(), panel.isVisible {
            panel.reloadData()
        }

        if DSConstants.audioExtensions.contains(ext) {
            dupPreviewImage.isHidden = false
            dupPreviewTextScroll.isHidden = true
            dupPreviewPlayBtn.isHidden = false
            dupPreviewPlayBtn.title = (playingAudioPath == path && activeSound?.isPlaying == true) ? "■ Stop Audio" : "▶ Play Audio"
            dupPreviewImage.image = NSWorkspace.shared.icon(forFile: path)
            return
        }

        dupPreviewPlayBtn.isHidden = true
        dupPreviewImage.image = NSWorkspace.shared.icon(forFile: path)

        // Load thumbnail / PDF page / DOCX text on background queue so UI never stutters!
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            if DSConstants.imageExtensions.contains(ext) {
                let img = DSImageIO.shared.loadThumbnail(url: url, maxPixel: 420)
                DispatchQueue.main.async {
                    guard self.previewReqId == reqId else { return }
                    self.dupPreviewImage.isHidden = false
                    self.dupPreviewTextScroll.isHidden = true
                    if let img = img { self.dupPreviewImage.image = img }
                }
            } else if ext == "pdf" || ["docx", "doc", "rtf", "rtfd", "odt"].contains(ext) {
                let docPrev = self.actions.loadDocumentPreview(path: path)
                DispatchQueue.main.async {
                    guard self.previewReqId == reqId else { return }
                    var extraInfo = ""
                    if docPrev.kind == "pdf" {
                        self.dupPreviewImage.isHidden = (docPrev.pageImage == nil)
                        if let pImg = docPrev.pageImage { self.dupPreviewImage.image = pImg }
                        self.dupPreviewTextScroll.isHidden = false
                        self.dupPreviewTextView.string = docPrev.textSnippet.isEmpty
                            ? "(Scanned PDF — click Quick Look to view full pages)"
                            : docPrev.textSnippet
                        extraInfo = "Pages: \(docPrev.pageCount) · Words (preview): ~\(docPrev.wordCount)\n"
                    } else if docPrev.kind == "docx" {
                        self.dupPreviewImage.isHidden = true
                        self.dupPreviewTextScroll.isHidden = false
                        self.dupPreviewTextView.string = docPrev.textSnippet.isEmpty
                            ? "(Click Quick Look to inspect full document)"
                            : docPrev.textSnippet
                        extraInfo = "Words: ~\(docPrev.wordCount) · Click Quick Look for formatted view\n"
                    }
                    if !extraInfo.isEmpty {
                        self.dupPreviewMeta.stringValue = """
                        Name: \(f.name)
                        Category: \(f.category) · Size: \(DSConstants.formatSize(f.size))
                        \(extraInfo)Modified: \(DSConstants.formatDate(f.mtime))
                        Status: \(f.selected ? "Selected for Removal" : "Kept (★)")\(f.isProtected ? " · Protected" : "")
                        Path: \(path)
                        """
                    }
                }
            } else if let textSnippet = self.actions.readTextPreview(path: path) {
                DispatchQueue.main.async {
                    guard self.previewReqId == reqId else { return }
                    self.dupPreviewImage.isHidden = true
                    self.dupPreviewTextScroll.isHidden = false
                    self.dupPreviewTextView.string = textSnippet
                }
            } else {
                DispatchQueue.main.async {
                    guard self.previewReqId == reqId else { return }
                    self.dupPreviewImage.isHidden = false
                    self.dupPreviewTextScroll.isHidden = true
                }
            }
        }
    }
}

// MARK: - Native macOS Quick Look DataSource & Delegate

extension DupSweepMainController: QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        return selectedDupFile() != nil ? 1 : 0
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        guard let f = selectedDupFile() else { return nil }
        return URL(fileURLWithPath: f.path) as NSURL
    }
}
