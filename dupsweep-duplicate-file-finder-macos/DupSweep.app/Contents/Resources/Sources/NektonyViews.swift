import Foundation
import AppKit
import QuickLookUI

// MARK: - Nektony Visual Screens: Merge Folders, Compare Folders & Compare Files

extension DupSweepMainController {

    // MARK: - MERGE FOLDERS SCREEN (Matches Screenshot 2)

    func buildMergeFoldersScreen() {
        let v = registerView("merge")
        let bottom = makeBottomBar(in: v)

        let titleLbl = NSTextField(labelWithString: "Merge folders")
        titleLbl.font = .systemFont(ofSize: 24, weight: .bold)
        titleLbl.textColor = DSColors.textPrimary
        titleLbl.alignment = .center
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        let subLbl = NSTextField(labelWithString: "Organize and merge folders without duplicates.")
        subLbl.font = .systemFont(ofSize: 13)
        subLbl.textColor = DSColors.textSecondary
        subLbl.alignment = .center
        subLbl.translatesAutoresizingMaskIntoConstraints = false

        mergeCardA.translatesAutoresizingMaskIntoConstraints = false
        mergeCardB.translatesAutoresizingMaskIntoConstraints = false
        mergeCardA.onPickedPath = { [weak self] p in
            self?.cmpAField.stringValue = p
            self?.updateMergeReviewButton()
        }
        mergeCardB.onPickedPath = { [weak self] p in
            self?.cmpBField.stringValue = p
            self?.updateMergeReviewButton()
        }

        let connector = DSMergeConnectorView()
        connector.translatesAutoresizingMaskIntoConstraints = false

        let cardsWrap = NSView()
        cardsWrap.translatesAutoresizingMaskIntoConstraints = false
        [mergeCardA, connector, mergeCardB].forEach { cardsWrap.addSubview($0) }
        NSLayoutConstraint.activate([
            mergeCardA.leadingAnchor.constraint(equalTo: cardsWrap.leadingAnchor),
            mergeCardA.topAnchor.constraint(equalTo: cardsWrap.topAnchor),
            mergeCardA.bottomAnchor.constraint(equalTo: cardsWrap.bottomAnchor),
            mergeCardA.widthAnchor.constraint(equalToConstant: 290),

            connector.leadingAnchor.constraint(equalTo: mergeCardA.trailingAnchor, constant: 12),
            connector.centerYAnchor.constraint(equalTo: cardsWrap.centerYAnchor),
            connector.widthAnchor.constraint(equalToConstant: 100),
            connector.heightAnchor.constraint(equalToConstant: 80),

            mergeCardB.leadingAnchor.constraint(equalTo: connector.trailingAnchor, constant: 12),
            mergeCardB.topAnchor.constraint(equalTo: cardsWrap.topAnchor),
            mergeCardB.bottomAnchor.constraint(equalTo: cardsWrap.bottomAnchor),
            mergeCardB.trailingAnchor.constraint(equalTo: cardsWrap.trailingAnchor),
            mergeCardB.widthAnchor.constraint(equalToConstant: 290)
        ])

        // Compact Policy Bar
        let optBar = makeCard()
        let polLbl = NSTextField(labelWithString: "Conflict Policy:")
        polLbl.font = .systemFont(ofSize: 12)
        mergeVisualPolicyPopup.addItems(withTitles: ["Keep Newest", "Keep Largest", "Skip Existing", "Rename Conflicts"])
        mergeVisualPolicyPopup.controlSize = .small
        mergeVisualMoveChk.controlSize = .small
        let multiBtn = NSButton(title: "Multi-Folder & Intersection…", target: self, action: #selector(actionOpenAdvancedMerge))
        multiBtn.bezelStyle = .rounded; multiBtn.controlSize = .small
        let optRow = NSStackView(views: [polLbl, mergeVisualPolicyPopup, mergeVisualMoveChk, multiBtn])
        optRow.orientation = .horizontal; optRow.spacing = 12; optRow.translatesAutoresizingMaskIntoConstraints = false
        optBar.addSubview(optRow)
        NSLayoutConstraint.activate([
            optRow.topAnchor.constraint(equalTo: optBar.topAnchor, constant: 8),
            optRow.bottomAnchor.constraint(equalTo: optBar.bottomAnchor, constant: -8),
            optRow.centerXAnchor.constraint(equalTo: optBar.centerXAnchor)
        ])

        mergeVisualStatusLbl.font = .systemFont(ofSize: 12, weight: .medium)
        mergeVisualStatusLbl.textColor = DSColors.textSecondary
        mergeVisualStatusLbl.alignment = .center
        mergeVisualStatusLbl.translatesAutoresizingMaskIntoConstraints = false

        [titleLbl, subLbl, cardsWrap, optBar, mergeVisualStatusLbl].forEach { v.addSubview($0) }
        NSLayoutConstraint.activate([
            titleLbl.topAnchor.constraint(equalTo: v.topAnchor, constant: 28),
            titleLbl.centerXAnchor.constraint(equalTo: v.centerXAnchor),

            subLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 4),
            subLbl.centerXAnchor.constraint(equalTo: v.centerXAnchor),

            cardsWrap.topAnchor.constraint(equalTo: subLbl.bottomAnchor, constant: 36),
            cardsWrap.centerXAnchor.constraint(equalTo: v.centerXAnchor),
            cardsWrap.heightAnchor.constraint(equalToConstant: 360),

            optBar.topAnchor.constraint(equalTo: cardsWrap.bottomAnchor, constant: 24),
            optBar.centerXAnchor.constraint(equalTo: v.centerXAnchor),
            optBar.widthAnchor.constraint(equalToConstant: 704),

            mergeVisualStatusLbl.topAnchor.constraint(equalTo: optBar.bottomAnchor, constant: 12),
            mergeVisualStatusLbl.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 24),
            mergeVisualStatusLbl.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -24)
        ])

        let dryBtn = NSButton(title: "Preview (Dry Run)", target: self, action: #selector(actionVisualMergeDry))
        dryBtn.bezelStyle = .rounded; dryBtn.translatesAutoresizingMaskIntoConstraints = false

        mergeReviewBtn.target = self; mergeReviewBtn.action = #selector(actionVisualMergeRun)
        mergeReviewBtn.bezelStyle = .rounded
        mergeReviewBtn.bezelColor = NSColor(hex: "#1E88F5")
        mergeReviewBtn.isEnabled = false
        mergeReviewBtn.translatesAutoresizingMaskIntoConstraints = false

        bottom.addSubview(dryBtn); bottom.addSubview(mergeReviewBtn)
        NSLayoutConstraint.activate([
            dryBtn.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 24),
            dryBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),

            mergeReviewBtn.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -24),
            mergeReviewBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            mergeReviewBtn.widthAnchor.constraint(greaterThanOrEqualToConstant: 160)
        ])
    }

    func updateMergeReviewButton() {
        mergeReviewBtn.isEnabled = !mergeCardA.selectedPath.isEmpty && !mergeCardB.selectedPath.isEmpty
    }

    @objc func actionOpenAdvancedMerge() { switchToView("compare_results") }

    @objc func actionVisualMergeDry() { runVisualMerge(dryRun: true) }
    @objc func actionVisualMergeRun() { runVisualMerge(dryRun: false) }

    func runVisualMerge(dryRun: Bool) {
        let a = mergeCardA.selectedPath
        let b = mergeCardB.selectedPath
        guard !a.isEmpty, !b.isEmpty else {
            showToast("Choose both Source and Target folders first")
            return
        }
        cmpAField.stringValue = a
        cmpBField.stringValue = b
        mergePolicyPopup.selectItem(at: mergeVisualPolicyPopup.indexOfSelectedItem)
        mergeMoveChk.state = mergeVisualMoveChk.state
        switchToView("compare_results")
        runTwoFolderMerge(dryRun: dryRun)
    }

    // MARK: - COMPARE FOLDERS SCREEN (Matches Screenshot 3)

    func buildCompareFoldersScreen() {
        let v = registerView("compare_folders")
        let bottom = makeBottomBar(in: v)

        let titleLbl = NSTextField(labelWithString: "Compare folders")
        titleLbl.font = .systemFont(ofSize: 24, weight: .bold)
        titleLbl.textColor = DSColors.textPrimary
        titleLbl.alignment = .center
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        let subLbl = NSTextField(labelWithString: "Compare folders to check if they are identical.")
        subLbl.font = .systemFont(ofSize: 13)
        subLbl.textColor = DSColors.textSecondary
        subLbl.alignment = .center
        subLbl.translatesAutoresizingMaskIntoConstraints = false

        cmpFolderCardA.translatesAutoresizingMaskIntoConstraints = false
        cmpFolderCardB.translatesAutoresizingMaskIntoConstraints = false
        cmpFolderCardA.onPickedPath = { [weak self] p in
            self?.cmpAField.stringValue = p
            self?.updateCompareFoldersButton()
        }
        cmpFolderCardB.onPickedPath = { [weak self] p in
            self?.cmpBField.stringValue = p
            self?.updateCompareFoldersButton()
        }

        let arrows = DSCompareArrowsView()
        arrows.translatesAutoresizingMaskIntoConstraints = false

        let cardsWrap = NSView()
        cardsWrap.translatesAutoresizingMaskIntoConstraints = false
        [cmpFolderCardA, arrows, cmpFolderCardB].forEach { cardsWrap.addSubview($0) }
        NSLayoutConstraint.activate([
            cmpFolderCardA.leadingAnchor.constraint(equalTo: cardsWrap.leadingAnchor),
            cmpFolderCardA.topAnchor.constraint(equalTo: cardsWrap.topAnchor),
            cmpFolderCardA.bottomAnchor.constraint(equalTo: cardsWrap.bottomAnchor),
            cmpFolderCardA.widthAnchor.constraint(equalToConstant: 290),

            arrows.leadingAnchor.constraint(equalTo: cmpFolderCardA.trailingAnchor, constant: 12),
            arrows.centerYAnchor.constraint(equalTo: cardsWrap.centerYAnchor),
            arrows.widthAnchor.constraint(equalToConstant: 100),
            arrows.heightAnchor.constraint(equalToConstant: 80),

            cmpFolderCardB.leadingAnchor.constraint(equalTo: arrows.trailingAnchor, constant: 12),
            cmpFolderCardB.topAnchor.constraint(equalTo: cardsWrap.topAnchor),
            cmpFolderCardB.bottomAnchor.constraint(equalTo: cardsWrap.bottomAnchor),
            cmpFolderCardB.trailingAnchor.constraint(equalTo: cardsWrap.trailingAnchor),
            cmpFolderCardB.widthAnchor.constraint(equalToConstant: 290)
        ])

        [titleLbl, subLbl, cardsWrap].forEach { v.addSubview($0) }
        NSLayoutConstraint.activate([
            titleLbl.topAnchor.constraint(equalTo: v.topAnchor, constant: 28),
            titleLbl.centerXAnchor.constraint(equalTo: v.centerXAnchor),

            subLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 4),
            subLbl.centerXAnchor.constraint(equalTo: v.centerXAnchor),

            cardsWrap.topAnchor.constraint(equalTo: subLbl.bottomAnchor, constant: 44),
            cardsWrap.centerXAnchor.constraint(equalTo: v.centerXAnchor),
            cardsWrap.heightAnchor.constraint(equalToConstant: 370)
        ])

        cmpFoldersActionBtn.target = self; cmpFoldersActionBtn.action = #selector(actionRunVisualCompareFolders)
        cmpFoldersActionBtn.bezelStyle = .rounded
        cmpFoldersActionBtn.bezelColor = NSColor(hex: "#1E88F5")
        cmpFoldersActionBtn.isEnabled = false
        cmpFoldersActionBtn.translatesAutoresizingMaskIntoConstraints = false

        bottom.addSubview(cmpFoldersActionBtn)
        NSLayoutConstraint.activate([
            cmpFoldersActionBtn.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -24),
            cmpFoldersActionBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            cmpFoldersActionBtn.widthAnchor.constraint(greaterThanOrEqualToConstant: 170)
        ])
    }

    func updateCompareFoldersButton() {
        cmpFoldersActionBtn.isEnabled = !cmpFolderCardA.selectedPath.isEmpty && !cmpFolderCardB.selectedPath.isEmpty
    }

    @objc func actionRunVisualCompareFolders() {
        cmpAField.stringValue = cmpFolderCardA.selectedPath
        cmpBField.stringValue = cmpFolderCardB.selectedPath
        switchToView("compare_results")
        actionRunCompare()
    }

    // MARK: - COMPARE FILES SCREEN (Matches Screenshot 4 + Side-by-Side PDF/DOCX/Text Diff)

    func buildCompareFilesScreen() {
        let v = registerView("compare_files")
        let bottom = makeBottomBar(in: v)

        let titleLbl = NSTextField(labelWithString: "Compare files")
        titleLbl.font = .systemFont(ofSize: 24, weight: .bold)
        titleLbl.textColor = DSColors.textPrimary
        titleLbl.alignment = .center
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        let subLbl = NSTextField(labelWithString: "Compare files to check if they are identical (SHA-256 + PDF/DOCX/Text preview).")
        subLbl.font = .systemFont(ofSize: 13)
        subLbl.textColor = DSColors.textSecondary
        subLbl.alignment = .center
        subLbl.translatesAutoresizingMaskIntoConstraints = false

        cmpFileCardA.translatesAutoresizingMaskIntoConstraints = false
        cmpFileCardB.translatesAutoresizingMaskIntoConstraints = false
        cmpFileCardA.onPickedPath = { [weak self] _ in self?.updateCompareFilesButton() }
        cmpFileCardB.onPickedPath = { [weak self] _ in self?.updateCompareFilesButton() }

        let arrows = DSCompareArrowsView()
        arrows.translatesAutoresizingMaskIntoConstraints = false

        let cardsWrap = NSView()
        cardsWrap.translatesAutoresizingMaskIntoConstraints = false
        [cmpFileCardA, arrows, cmpFileCardB].forEach { cardsWrap.addSubview($0) }
        NSLayoutConstraint.activate([
            cmpFileCardA.leadingAnchor.constraint(equalTo: cardsWrap.leadingAnchor),
            cmpFileCardA.topAnchor.constraint(equalTo: cardsWrap.topAnchor),
            cmpFileCardA.bottomAnchor.constraint(equalTo: cardsWrap.bottomAnchor),
            cmpFileCardA.widthAnchor.constraint(equalToConstant: 290),

            arrows.leadingAnchor.constraint(equalTo: cmpFileCardA.trailingAnchor, constant: 12),
            arrows.centerYAnchor.constraint(equalTo: cardsWrap.centerYAnchor),
            arrows.widthAnchor.constraint(equalToConstant: 100),
            arrows.heightAnchor.constraint(equalToConstant: 80),

            cmpFileCardB.leadingAnchor.constraint(equalTo: arrows.trailingAnchor, constant: 12),
            cmpFileCardB.topAnchor.constraint(equalTo: cardsWrap.topAnchor),
            cmpFileCardB.bottomAnchor.constraint(equalTo: cardsWrap.bottomAnchor),
            cmpFileCardB.trailingAnchor.constraint(equalTo: cardsWrap.trailingAnchor),
            cmpFileCardB.widthAnchor.constraint(equalToConstant: 290)
        ])

        // Result Banner + Side-by-Side Text/Metadata Readout
        cmpFilesResultCard.isHidden = true
        cmpFilesResultCard.translatesAutoresizingMaskIntoConstraints = false

        cmpFilesVerdictLbl.font = .systemFont(ofSize: 15, weight: .bold)
        cmpFilesVerdictLbl.alignment = .center
        cmpFilesVerdictLbl.translatesAutoresizingMaskIntoConstraints = false

        cmpFilesDetailsLbl.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
        cmpFilesDetailsLbl.textColor = DSColors.textSecondary
        cmpFilesDetailsLbl.translatesAutoresizingMaskIntoConstraints = false

        cmpFilesResultCard.addSubview(cmpFilesVerdictLbl)
        cmpFilesResultCard.addSubview(cmpFilesDetailsLbl)
        NSLayoutConstraint.activate([
            cmpFilesVerdictLbl.topAnchor.constraint(equalTo: cmpFilesResultCard.topAnchor, constant: 12),
            cmpFilesVerdictLbl.leadingAnchor.constraint(equalTo: cmpFilesResultCard.leadingAnchor, constant: 16),
            cmpFilesVerdictLbl.trailingAnchor.constraint(equalTo: cmpFilesResultCard.trailingAnchor, constant: -16),

            cmpFilesDetailsLbl.topAnchor.constraint(equalTo: cmpFilesVerdictLbl.bottomAnchor, constant: 8),
            cmpFilesDetailsLbl.leadingAnchor.constraint(equalTo: cmpFilesResultCard.leadingAnchor, constant: 16),
            cmpFilesDetailsLbl.trailingAnchor.constraint(equalTo: cmpFilesResultCard.trailingAnchor, constant: -16),
            cmpFilesDetailsLbl.bottomAnchor.constraint(equalTo: cmpFilesResultCard.bottomAnchor, constant: -12)
        ])

        [titleLbl, subLbl, cardsWrap, cmpFilesResultCard].forEach { v.addSubview($0) }
        NSLayoutConstraint.activate([
            titleLbl.topAnchor.constraint(equalTo: v.topAnchor, constant: 28),
            titleLbl.centerXAnchor.constraint(equalTo: v.centerXAnchor),

            subLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 4),
            subLbl.centerXAnchor.constraint(equalTo: v.centerXAnchor),

            cardsWrap.topAnchor.constraint(equalTo: subLbl.bottomAnchor, constant: 32),
            cardsWrap.centerXAnchor.constraint(equalTo: v.centerXAnchor),
            cardsWrap.heightAnchor.constraint(equalToConstant: 310),

            cmpFilesResultCard.topAnchor.constraint(equalTo: cardsWrap.bottomAnchor, constant: 20),
            cmpFilesResultCard.centerXAnchor.constraint(equalTo: v.centerXAnchor),
            cmpFilesResultCard.widthAnchor.constraint(equalToConstant: 704)
        ])

        cmpFilesDiffBtn.target = self; cmpFilesDiffBtn.action = #selector(actionCompareFilesTextDiff)
        cmpFilesDiffBtn.bezelStyle = .rounded
        cmpFilesDiffBtn.isHidden = true
        cmpFilesDiffBtn.translatesAutoresizingMaskIntoConstraints = false

        cmpFilesActionBtn.target = self; cmpFilesActionBtn.action = #selector(actionRunCompareFiles)
        cmpFilesActionBtn.bezelStyle = .rounded
        cmpFilesActionBtn.bezelColor = NSColor(hex: "#1E88F5")
        cmpFilesActionBtn.isEnabled = false
        cmpFilesActionBtn.translatesAutoresizingMaskIntoConstraints = false

        bottom.addSubview(cmpFilesDiffBtn); bottom.addSubview(cmpFilesActionBtn)
        NSLayoutConstraint.activate([
            cmpFilesDiffBtn.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 24),
            cmpFilesDiffBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),

            cmpFilesActionBtn.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -24),
            cmpFilesActionBtn.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            cmpFilesActionBtn.widthAnchor.constraint(greaterThanOrEqualToConstant: 170)
        ])
    }

    func updateCompareFilesButton() {
        cmpFilesActionBtn.isEnabled = !cmpFileCardA.selectedPath.isEmpty && !cmpFileCardB.selectedPath.isEmpty
    }

    @objc func actionRunCompareFiles() {
        let pA = cmpFileCardA.selectedPath
        let pB = cmpFileCardB.selectedPath
        guard !pA.isEmpty, !pB.isEmpty else { return }

        cmpFilesResultCard.isHidden = false
        cmpFilesVerdictLbl.stringValue = "Comparing SHA-256 hashes…"
        cmpFilesVerdictLbl.textColor = DSColors.accentBlue

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let fm = FileManager.default
            let attrA = try? fm.attributesOfItem(atPath: pA)
            let attrB = try? fm.attributesOfItem(atPath: pB)
            let szA = (attrA?[.size] as? NSNumber)?.int64Value ?? 0
            let szB = (attrB?[.size] as? NSNumber)?.int64Value ?? 0
            let mA = (attrA?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            let mB = (attrB?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0

            let hA = self.engine.fullSHA256(path: pA) ?? "error"
            let hB = self.engine.fullSHA256(path: pB) ?? "error"
            let identical = (szA == szB && hA == hB && hA != "error")

            let prevA = self.actions.loadDocumentPreview(path: pA)
            let prevB = self.actions.loadDocumentPreview(path: pB)
            var extra = ""
            if prevA.kind == "pdf" || prevB.kind == "pdf" {
                extra = "\nPDF Pages: A = \(prevA.pageCount) pg  |  B = \(prevB.pageCount) pg"
            } else if prevA.kind == "docx" || prevB.kind == "docx" {
                extra = "\nDOCX Words: A = ~\(prevA.wordCount) words  |  B = ~\(prevB.wordCount) words"
            }

            DispatchQueue.main.async {
                if identical {
                    self.cmpFilesVerdictLbl.stringValue = "✓ Files are 100% Identical (Exact SHA-256 Match)"
                    self.cmpFilesVerdictLbl.textColor = DSColors.congratsFg
                } else {
                    self.cmpFilesVerdictLbl.stringValue = "≠ Files Are Different"
                    self.cmpFilesVerdictLbl.textColor = NSColor(hex: "#FFA91A")
                }
                self.cmpFilesDetailsLbl.stringValue = """
                File A: \((pA as NSString).lastPathComponent) · \(DSConstants.formatSize(szA)) · \(DSConstants.formatDate(mA))
                SHA256: \(hA)
                File B: \((pB as NSString).lastPathComponent) · \(DSConstants.formatSize(szB)) · \(DSConstants.formatDate(mB))
                SHA256: \(hB)\(extra)
                """
                self.cmpFilesDiffBtn.isHidden = identical
            }
        }
    }

    @objc func actionCompareFilesTextDiff() {
        let pA = cmpFileCardA.selectedPath
        let pB = cmpFileCardB.selectedPath
        guard !pA.isEmpty, !pB.isEmpty else { return }
        let lines = DSScanEngine.diffTextFiles(pathA: pA, pathB: pB)
        let panel = DSTextDiffPanel(relPath: "\((pA as NSString).lastPathComponent) vs \((pB as NSString).lastPathComponent)", lines: lines)
        window.beginSheet(panel)
    }

    // MARK: - Bulk Select Duplicates By Folder (Pro Feature Unlocked)

    @objc func actionBulkSelectByFolder() {
        guard var res = currentScanResult, !res.groups.isEmpty else {
            showToast("Run a scan first to bulk select by folder")
            return
        }
        guard let picked = pickFolder(title: "Select All Duplicates Inside This Folder") else { return }
        DSScanEngine.applyAutoSelectEx(
            groups: &res.groups,
            rule: "select_in_folder",
            targetFolder: picked,
            allowRemoveAll: store.getSettings().allowRemoveAllCopies
        )
        currentScanResult = res
        rebuildDupRows()
        showToast("✓ Selected duplicates inside \((picked as NSString).lastPathComponent)")
    }
}
