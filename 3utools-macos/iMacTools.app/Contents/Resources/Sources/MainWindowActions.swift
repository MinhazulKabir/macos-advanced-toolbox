import AppKit
import Foundation
import UniformTypeIdentifiers

// MARK: - Actions & Table Delegates

extension IMTMainWindowController: NSTableViewDataSource, NSTableViewDelegate {
    // MARK: - Top-Level Controls & USB Auto-Monitor

    func startUSBAutoMonitor() {
        usbPollTimer?.invalidate()
        usbPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.refreshDevices(silent: true)
        }
    }

    func setStatus(_ message: String) {
        DispatchQueue.main.async {
            self.statusLabel.stringValue = message
        }
    }

    func toggleTheme() {
        theme = IMTTheme(isDark: !theme.isDark)
        IMTStorage.shared.setDarkMode(theme.isDark)
        applyTheme()
        setStatus("Switched to \(theme.isDark ? "Dark" : "Light") appearance")
    }

    @objc func toggleThemeAction() { toggleTheme() }

    @objc func navButtonTapped(_ sender: NSButton) {
        switchTab(to: sender.tag)
    }

    @objc func devicePopupChangedAction() {
        let idx = devicePopup.indexOfSelectedItem
        if idx >= 0 && idx < displayedDevices.count {
            selectDevice(displayedDevices[idx])
        }
    }

    @objc func refreshDevicesAction() {
        refreshDevices(silent: false)
    }

    func refreshDevices(silent: Bool = false) {
        if isScanningDevices { return }
        isScanningDevices = true
        if !silent {
            setStatus("Scanning USB bus, IORegistry & usbmuxd for connected iPhones/iPads...")
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let live = IMTDeviceBridge.shared.discoverDevices(fastOnly: silent)
            let liveSet = Set(live.map { $0.udid })
            let history = IMTStorage.shared.state.deviceHistory.filter { h in
                !live.contains(where: { $0.udid == h.udid })
            }
            let merged = live + history

            DispatchQueue.main.async {
                self.isScanningDevices = false
                if silent && liveSet == self.lastLiveUDIDs && (live.isEmpty || (self.selectedDevice != nil && self.currentSummary != nil)) { return }
                self.lastLiveUDIDs = liveSet
                self.connectedDevices = live
                self.displayedDevices = merged

                self.devicePopup.removeAllItems()
                if merged.isEmpty {
                    self.devicePopup.addItem(withTitle: "No iDevice Connected")
                    self.selectedDevice = nil
                    self.updateSelectedDeviceUI()
                } else {
                    for d in merged {
                        let tag = d.isOnline ? "● " : "○ "
                        self.devicePopup.addItem(withTitle: "\(tag)\(d.name)")
                    }
                    if let cur = self.selectedDevice,
                       let idx = merged.firstIndex(where: { $0.udid == cur.udid }) {
                        self.devicePopup.selectItem(at: idx)
                        self.selectDevice(merged[idx])
                    } else {
                        self.devicePopup.selectItem(at: 0)
                        self.selectDevice(merged[0])
                    }
                }
                self.setStatus(live.isEmpty
                    ? "No live iDevice detected via USB (\(history.count) recent in history)"
                    : "Detected \(live.count) connected iDevice(s) — reading AppleSmartBattery BMS telemetry...")
            }
        }
    }

    func selectDevice(_ device: ConnectedDevice) {
        selectedDevice = device
        updateSelectedDeviceUI()

        DispatchQueue.global(qos: .userInitiated).async {
            let summary = IMTDeviceBridge.shared.fetchDeviceSummary(for: device)
            let report = VerificationReport.build(from: summary)
            DispatchQueue.main.async {
                guard self.selectedDevice?.udid == device.udid else { return }
                self.selectedDevice = summary.device
                self.currentSummary = summary
                self.currentReport = report
                self.updateSelectedDeviceUI()
                self.updateSummaryUI(summary, report: report)
            }
        }
    }

    private func updateSelectedDeviceUI() {
        guard let d = selectedDevice else {
            topDeviceTitleLabel.stringValue = "No iPhone or iPad Connected"
            topStatusBadge.stringValue = "Waiting for USB"
            heroTitleLabel.stringValue = "Connect Your iPhone or iPad via USB"
            heroSubLabel.stringValue = "Plug in your device and tap 'Trust This Computer'. Reads real BMS Battery Health even on non-Apple batteries."
            heroBadge1.stringValue = "macOS Native"
            heroBadge2.stringValue = "Raw BMS Ready"
            flashModeLabel.stringValue = "Device Mode: Waiting for USB connection."
            for (_, lbl) in overviewSpecLabels { lbl.stringValue = "—" }
            storageBar.progress = 0
            batteryBar.progress = 0
            kpiHealthVal.stringValue = "—"
            kpiCycleVal.stringValue = "—"
            kpiCapVal.stringValue = "—"
            kpiTempVal.stringValue = "—"
            applyTheme()
            return
        }

        topDeviceTitleLabel.stringValue = "\(d.name) • \(d.marketingName)"
        topStatusBadge.stringValue = d.isOnline ? "Online (\(d.connectionType))" : "Offline"
        heroTitleLabel.stringValue = "\(d.name) (\(d.marketingName))"
        heroSubLabel.stringValue = "iOS \(d.iosVersion)\(d.buildVersion.isEmpty ? "" : " (\(d.buildVersion))") • \(d.displayRegion) • \(d.activationState)"
        heroBadge1.stringValue = d.isOnline ? "USB Live" : "History"
        heroBadge2.stringValue = d.displayOrigin
        flashModeLabel.stringValue = "Connected: \(d.name) (\(d.marketingName)) — State: \(d.activationState)"

        overviewSpecLabels["model"]?.stringValue = "\(d.marketingName) (\(d.productType.isEmpty ? "Apple" : d.productType))"
        overviewSpecLabels["ios"]?.stringValue = d.buildVersion.isEmpty ? d.iosVersion : "\(d.iosVersion) (\(d.buildVersion))"
        overviewSpecLabels["region"]?.stringValue = d.displayRegion
        overviewSpecLabels["origin"]?.stringValue = d.displayOrigin
        overviewSpecLabels["activation"]?.stringValue = d.activationState
        overviewSpecLabels["platform"]?.stringValue = IMTConstants.chipLabel(for: d.hardwarePlatform)
        overviewSpecLabels["serial"]?.stringValue = d.serialNumber.isEmpty ? "—" : d.serialNumber
        overviewSpecLabels["udid"]?.stringValue = d.udid
        overviewSpecLabels["ecid"]?.stringValue = d.ecid.isEmpty ? "—" : d.ecid
        overviewSpecLabels["imei"]?.stringValue = d.imei.isEmpty ? "—" : d.imei
        overviewSpecLabels["wifi"]?.stringValue = d.wifiMAC.isEmpty ? "—" : d.wifiMAC
        overviewSpecLabels["conn"]?.stringValue = d.isOnline ? d.connectionType : "Last seen \(d.lastSeen)"
        applyTheme()
    }

    private func updateSummaryUI(_ summary: DeviceSummary, report: VerificationReport) {
        let s = summary.storage
        if s.totalDataCapacity > 0 {
            storageBar.progress = s.usedPercent / 100.0
            storageStatLabel.stringValue = "\(IMTConstants.formatBytes(s.usedBytes)) used of \(IMTConstants.formatBytes(s.totalDataCapacity)) (\(Int(s.usedPercent.rounded()))%)"
        } else {
            storageBar.progress = 0.05
            storageStatLabel.stringValue = "Unlock & Trust iPhone via USB to inspect live flash storage usage."
        }

        let b = summary.battery
        let designMAh = b.effectiveDesignMAh
        if b.healthPercent > 0 {
            batteryBar.progress = min(1.0, Double(b.healthPercent) / 100.0)
            let capPart = (b.effectiveMaxMAh > 0 && designMAh > 0) ? " • \(b.effectiveMaxMAh)/\(designMAh) mAh" : (designMAh > 0 ? " • Design \(designMAh) mAh" : "")
            let tempPart = b.temperatureC > 0 ? String(format: " • %.1f°C", b.temperatureC) : ""
            batteryStatLabel.stringValue = "Original Health: \(b.healthPercent)% • Cycles: \(b.cycleCount)\(capPart)\(tempPart)"

            kpiHealthVal.stringValue = "\(b.healthPercent)%"
            kpiHealthVal.textColor = b.healthPercent >= 85 ? theme.success : theme.warning
            kpiCycleVal.stringValue = b.cycleCount > 0 ? "\(b.cycleCount) Cycles" : "—"
            if b.effectiveMaxMAh > 0 && designMAh > 0 {
                kpiCapVal.stringValue = "\(b.effectiveMaxMAh) / \(designMAh) mAh"
            } else if designMAh > 0 {
                kpiCapVal.stringValue = "Design \(designMAh) mAh"
            } else {
                kpiCapVal.stringValue = "—"
            }
            kpiTempVal.stringValue = (b.temperatureC > 0 && b.voltageMV > 0)
                ? String(format: "%.1f°C • %.2fV", b.temperatureC, Double(b.voltageMV) / 1000.0)
                : (b.voltageMV > 0 ? String(format: "%.2fV • %d%%", Double(b.voltageMV) / 1000.0, b.currentPercent) : (b.currentPercent > 0 ? "\(b.currentPercent)% Charge" : "—"))
        } else {
            batteryBar.progress = Double(max(5, b.currentPercent)) / 100.0
            let desNote = designMAh > 0 ? "Design: \(designMAh) mAh • " : ""
            batteryStatLabel.stringValue = "\(desNote)Cycles: \(b.cycleCount) • Charge: \(b.currentPercent)% • Import .ips if aftermarket BMS locks raw mAh."
            kpiHealthVal.stringValue = b.cycleCount > 0 ? "BMS Locked" : "Trust USB"
            kpiHealthVal.textColor = theme.warning
            kpiCycleVal.stringValue = b.cycleCount > 0 ? "\(b.cycleCount) Cycles" : "—"
            kpiCapVal.stringValue = designMAh > 0 ? "— / \(designMAh) mAh" : "—"
            kpiTempVal.stringValue = (b.temperatureC > 0 && b.voltageMV > 0)
                ? String(format: "%.1f°C • %.2fV", b.temperatureC, Double(b.voltageMV) / 1000.0)
                : (b.currentPercent > 0 ? "\(b.currentPercent)% Charge" : "—")
        }

        verifyScoreLabel.stringValue = "\(report.score) / 100"
        verifyVerdictLabel.stringValue = "\(report.verdict) • \(report.items.count) hardware checks"
        verifyTableView.reloadData()
    }

    // MARK: - Verification & Original Battery (.ips) Actions

    @objc func runVerificationAction() {
        guard let d = selectedDevice else {
            showAlert(title: "No Device Selected", message: "Connect an iPhone or iPad via USB first, or click 'Import .ips' to read Original Battery Health from an iPhone Analytics file.")
            return
        }
        switchTab(to: 1)
        setStatus("Reading live AppleSmartBattery BMS telemetry for \(d.name)...")
        DispatchQueue.global(qos: .userInitiated).async {
            let summary = IMTDeviceBridge.shared.fetchDeviceSummary(for: d)
            let report = VerificationReport.build(from: summary)
            IMTStorage.shared.saveVerificationReport(report)
            DispatchQueue.main.async {
                self.selectedDevice = summary.device
                self.currentSummary = summary
                self.currentReport = report
                self.updateSelectedDeviceUI()
                self.updateSummaryUI(summary, report: report)
                self.setStatus("Verification complete: \(report.score)/100 | Original Battery Health: \(summary.battery.healthPercent > 0 ? "\(summary.battery.healthPercent)%" : "Awaiting Trust")")
            }
        }
    }

    @objc func importAnalyticsIPSAction() {
        let panel = NSOpenPanel()
        panel.title = "Select iPhone Analytics-*.ips File (for Original Battery Health & Cycle Count)"
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let (ok, bat, msg) = IMTDeviceBridge.shared.parseAnalyticsIPS(at: url)
        setStatus(msg)
        if ok, let b = bat {
            let baseDev = selectedDevice ?? ConnectedDevice(
                udid: "ANALYTICS-IPS", name: url.lastPathComponent, productType: "iPhone",
                marketingName: "iPhone (Analytics .ips)", iosVersion: "iOS", buildVersion: "",
                connectionType: "Analytics File", serialNumber: "", modelNumber: "", regionInfo: "",
                ecid: "", imei: "", wifiMAC: "", bluetoothMAC: "", activationState: "Verified via Analytics",
                hardwarePlatform: "Apple Silicon", color: "", lastSeen: IMTConstants.isoTimestamp(),
                isOnline: false, devicectlIdentifier: ""
            )
            let summary = DeviceSummary(device: baseDev, battery: b, storage: currentSummary?.storage ?? StorageInfo())
            let report = VerificationReport.build(from: summary)
            currentSummary = summary
            currentReport = report
            switchTab(to: 1)
            updateSummaryUI(summary, report: report)
            showAlert(title: "Original Battery Health Extracted", message: "\(msg)\nDesign Capacity: \(b.designCapacity) mAh\nReal Max Capacity: \(b.effectiveMaxMAh) mAh")
        } else {
            showAlert(title: "Analytics File Notice", message: msg)
        }
    }

    @objc func exportVerificationHTMLAction() {
        guard let report = currentReport else {
            showAlert(title: "No Report Ready", message: "Select a device and click 'Verify' (or 'Import .ips') first.")
            return
        }
        IMTConstants.ensureDirectories()
        let safe = report.deviceName.replacingOccurrences(of: "/", with: "-")
        let url = IMTConstants.exportsDir.appendingPathComponent("\(safe)_Verification_Report.html")
        do {
            try report.toHTML().write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            setStatus("Exported HTML Verification Report to ~/iMacTools Exports")
        } catch {
            showAlert(title: "Export Failed", message: error.localizedDescription)
        }
    }

    @objc func exportVerificationTXTAction() {
        guard let report = currentReport else {
            showAlert(title: "No Report Ready", message: "Select a device and click 'Verify' (or 'Import .ips') first.")
            return
        }
        IMTConstants.ensureDirectories()
        let safe = report.deviceName.replacingOccurrences(of: "/", with: "-")
        let url = IMTConstants.exportsDir.appendingPathComponent("\(safe)_Verification_Report.txt")
        do {
            try report.toText().write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            setStatus("Exported TXT Verification Report to ~/iMacTools Exports")
        } catch {
            showAlert(title: "Export Failed", message: error.localizedDescription)
        }
    }

    // MARK: - Apps Manager Actions

    @objc func loadAppsAction() {
        guard let d = selectedDevice else {
            showAlert(title: "No Device Connected", message: "Connect an iPhone or iPad via USB to list installed apps.")
            return
        }
        setStatus("Loading installed apps from \(d.name)...")
        DispatchQueue.global(qos: .userInitiated).async {
            let apps = IMTDeviceBridge.shared.listApps(for: d)
            DispatchQueue.main.async {
                self.installedApps = apps
                self.applyAppFilter()
                self.setStatus(apps.isEmpty
                    ? "No apps returned (requires Xcode devicectl + iPhone Developer Mode enabled)."
                    : "Loaded \(apps.count) installed app(s) from \(d.name)")
            }
        }
    }

    @objc func filterAppsAction() { applyAppFilter() }

    private func applyAppFilter() {
        let q = appSearchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        filteredApps = q.isEmpty ? installedApps : installedApps.filter {
            $0.name.lowercased().contains(q) || $0.bundleID.lowercased().contains(q)
        }
        appsTableView.reloadData()
    }

    @objc func installIPAAction() {
        guard let d = selectedDevice else {
            showAlert(title: "No Device Selected", message: "Connect an iPhone or iPad via USB first.")
            return
        }
        let panel = NSOpenPanel()
        panel.title = "Select .ipa or .app Bundle to Install"
        panel.canChooseFiles = true
        guard panel.runModal() == .OK, let url = panel.url else { return }

        setStatus("Installing \(url.lastPathComponent) onto \(d.name)...")
        DispatchQueue.global(qos: .userInitiated).async {
            let (ok, msg) = IMTDeviceBridge.shared.installIPA(device: d, ipaPath: url.path)
            DispatchQueue.main.async {
                self.setStatus(msg)
                self.showAlert(title: ok ? "App Installed" : "Install Notice", message: msg)
                if ok { self.loadAppsAction() }
            }
        }
    }

    @objc func launchAppAction() {
        guard let d = selectedDevice else { return }
        let row = appsTableView.selectedRow
        guard row >= 0 && row < filteredApps.count else {
            showAlert(title: "Select an App", message: "Choose an app from the list to launch.")
            return
        }
        let app = filteredApps[row]
        DispatchQueue.global(qos: .userInitiated).async {
            let (_, msg) = IMTDeviceBridge.shared.launchApp(device: d, bundleID: app.bundleID)
            DispatchQueue.main.async { self.setStatus(msg) }
        }
    }

    @objc func uninstallAppAction() {
        guard let d = selectedDevice else { return }
        let row = appsTableView.selectedRow
        guard row >= 0 && row < filteredApps.count else {
            showAlert(title: "Select an App", message: "Choose an app from the list to uninstall.")
            return
        }
        let app = filteredApps[row]
        let alert = NSAlert()
        alert.messageText = "Uninstall \(app.name)?"
        alert.informativeText = "Bundle ID: \(app.bundleID)"
        alert.addButton(withTitle: "Uninstall")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        setStatus("Uninstalling \(app.bundleID)...")
        DispatchQueue.global(qos: .userInitiated).async {
            let (ok, msg) = IMTDeviceBridge.shared.uninstallApp(device: d, bundleID: app.bundleID)
            DispatchQueue.main.async {
                self.setStatus(msg)
                if ok { self.loadAppsAction() } else { self.showAlert(title: "Uninstall Failed", message: msg) }
            }
        }
    }

    // MARK: - Media & Photos Actions

    func refreshMediaList() {
        let all = IMTDeviceBridge.shared.listDirectory(at: IMTConstants.exportsDir).filter { !$0.isDirectory }
        mediaEntries = selectedMediaCategory == "All" ? all : all.filter { $0.category == selectedMediaCategory }
        mediaTableView.reloadData()
    }

    @objc func mediaDoubleClickAction() {
        let row = mediaTableView.clickedRow
        guard row >= 0 && row < mediaEntries.count else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: mediaEntries[row].fullPath))
    }

    @objc func convertHEICAction() {
        let panel = NSOpenPanel()
        panel.title = "Select HEIC / PNG / Image Files to Convert to JPG"
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        setStatus("Converting \(panel.urls.count) image(s) natively with Apple ImageIO...")
        DispatchQueue.global(qos: .userInitiated).async {
            let (count, lastURL, msg) = IMTDeviceBridge.shared.convertImages(urls: panel.urls, toFormat: "jpg", quality: 0.90)
            DispatchQueue.main.async {
                self.setStatus(msg)
                self.refreshMediaList()
                self.refreshFilesList()
                if count > 0, let u = lastURL { NSWorkspace.shared.activateFileViewerSelecting([u]) }
            }
        }
    }

    @objc func compressPhotosAction() {
        let panel = NSOpenPanel()
        panel.title = "Select Photos to Compress (Optimized JPEG)"
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        setStatus("Compressing \(panel.urls.count) photo(s) with Apple ImageIO...")
        DispatchQueue.global(qos: .userInitiated).async {
            let (count, lastURL, msg) = IMTDeviceBridge.shared.convertImages(urls: panel.urls, toFormat: "jpg", quality: 0.62)
            DispatchQueue.main.async {
                self.setStatus(msg)
                self.refreshMediaList()
                self.refreshFilesList()
                if count > 0, let u = lastURL { NSWorkspace.shared.activateFileViewerSelecting([u]) }
            }
        }
    }

    @objc func convertAudioAction() {
        let panel = NSOpenPanel()
        panel.title = "Select Audio File to Convert to AAC (.m4a)"
        panel.allowedContentTypes = [.audio]
        guard panel.runModal() == .OK, let src = panel.url else { return }
        setStatus("Converting \(src.lastPathComponent) to AAC (.m4a)...")
        DispatchQueue.global(qos: .userInitiated).async {
            let (ok, outURL, msg) = IMTDeviceBridge.shared.convertAudioToM4A(sourceURL: src)
            DispatchQueue.main.async {
                self.setStatus(msg)
                if ok, let u = outURL {
                    NSWorkspace.shared.activateFileViewerSelecting([u])
                    self.refreshMediaList()
                    self.refreshFilesList()
                } else {
                    self.showAlert(title: "Audio Conversion Failed", message: msg)
                }
            }
        }
    }

    // MARK: - Files Explorer Actions

    func refreshFilesList() {
        fileEntries = IMTDeviceBridge.shared.listDirectory(at: currentFilesURL)
        filesPathLabel.stringValue = currentFilesURL.path.replacingOccurrences(
            of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~"
        )
        filesTableView.reloadData()
    }

    @objc func filesGoUpAction() {
        let parent = currentFilesURL.deletingLastPathComponent()
        if parent.path != currentFilesURL.path {
            currentFilesURL = parent
            refreshFilesList()
        }
    }

    @objc func filesDoubleClickAction() {
        let row = filesTableView.clickedRow
        guard row >= 0 && row < fileEntries.count else { return }
        let item = fileEntries[row]
        let url = URL(fileURLWithPath: item.fullPath)
        if item.isDirectory { currentFilesURL = url; refreshFilesList() }
        else { NSWorkspace.shared.open(url) }
    }

    @objc func filesImportAction() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        var copied = 0
        for src in panel.urls {
            let dst = currentFilesURL.appendingPathComponent(src.lastPathComponent)
            try? FileManager.default.removeItem(at: dst)
            if (try? FileManager.default.copyItem(at: src, to: dst)) != nil { copied += 1 }
        }
        refreshFilesList()
        refreshMediaList()
        setStatus("Imported \(copied) file(s) into \(filesPathLabel.stringValue)")
    }

    @objc func filesNewFolderAction() {
        let alert = NSAlert()
        alert.messageText = "Create New Folder"
        alert.informativeText = "Enter a name for the new folder:"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = "New Folder"
        alert.accessoryView = field
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        try? FileManager.default.createDirectory(at: currentFilesURL.appendingPathComponent(name), withIntermediateDirectories: true)
        refreshFilesList()
    }

    @objc func filesRevealAction() { NSWorkspace.shared.open(currentFilesURL) }

    @objc func filesDeleteAction() {
        let row = filesTableView.selectedRow
        guard row >= 0 && row < fileEntries.count else { return }
        let item = fileEntries[row]
        try? FileManager.default.trashItem(at: URL(fileURLWithPath: item.fullPath), resultingItemURL: nil)
        refreshFilesList()
        refreshMediaList()
        setStatus("Moved \(item.name) to Trash")
    }

    // MARK: - Smart Flash & IPSW Actions

    @objc func inspectIPSWAction() {
        let panel = NSOpenPanel()
        panel.title = "Select Apple .ipsw Firmware File"
        panel.canChooseFiles = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        setStatus("Inspecting \(url.lastPathComponent) & computing SHA-256 checksum...")
        DispatchQueue.global(qos: .userInitiated).async {
            let (_, info, msg) = IMTDeviceBridge.shared.inspectIPSW(at: url)
            DispatchQueue.main.async {
                if let i = info {
                    let models = i.supportedTypes.prefix(6).map { IMTConstants.marketingName(for: $0) }.joined(separator: ", ")
                    self.ipswResultLabel.stringValue = "File: \(i.fileName) (\(IMTConstants.formatBytes(i.fileSizeBytes)))\niOS Version: \(i.productVersion) (Build \(i.buildVersion))\nSupported: \(models.isEmpty ? "Universal" : models)\nSHA-256: \(i.sha256)"
                }
                self.setStatus(msg)
            }
        }
    }

    @objc func openIPSWWebAction() {
        if let url = URL(string: "https://ipsw.me") { NSWorkspace.shared.open(url) }
    }

    // MARK: - Backup & Restore Actions

    func reloadBackupsList() {
        let local = IMTStorage.shared.state.backupRecords
        let finder = IMTDeviceBridge.shared.scanMobileSyncBackups()
        backupRecords = local + finder
        backupTableView.reloadData()
    }

    @objc func scanFinderBackupsAction() {
        reloadBackupsList()
        setStatus("Scanned \(backupRecords.count) total backup(s) (iMacTools + macOS MobileSync)")
    }

    @objc func createBackupAction() {
        guard let d = selectedDevice else {
            showAlert(title: "No Device Selected", message: "Connect an iPhone or iPad via USB first.")
            return
        }
        switchTab(to: 6)
        setStatus("Creating backup snapshot for \(d.name)...")
        DispatchQueue.global(qos: .userInitiated).async {
            let (ok, _, msg) = IMTDeviceBridge.shared.createBackupSnapshot(for: d)
            DispatchQueue.main.async {
                self.reloadBackupsList()
                self.setStatus(msg)
                if !ok { self.showAlert(title: "Backup Failed", message: msg) }
            }
        }
    }

    @objc func openBackupsFolderAction() {
        IMTConstants.ensureDirectories()
        NSWorkspace.shared.open(IMTConstants.backupsDir)
    }

    @objc func deleteBackupAction() {
        let row = backupTableView.selectedRow
        guard row >= 0 && row < backupRecords.count else { return }
        let rec = backupRecords[row]
        if rec.id.hasPrefix("mobilesync-") {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: rec.path)])
            setStatus("Revealed macOS Finder backup in Finder for safe management")
            return
        }
        try? FileManager.default.trashItem(at: URL(fileURLWithPath: rec.path), resultingItemURL: nil)
        IMTStorage.shared.removeBackupRecord(id: rec.id)
        reloadBackupsList()
        setStatus("Deleted backup snapshot for \(rec.deviceName)")
    }

    // MARK: - Complete 3uTools Toolbox Actions

    @objc func makeRingtoneAction() {
        let panel = NSOpenPanel()
        panel.title = "Choose Audio File (MP3, WAV, M4A, AIFF)"
        panel.allowedContentTypes = [.audio]
        guard panel.runModal() == .OK, let src = panel.url else { return }
        setStatus("Converting \(src.lastPathComponent) to Apple .m4r ringtone via afconvert...")
        DispatchQueue.global(qos: .userInitiated).async {
            let (ok, outURL, msg) = IMTDeviceBridge.shared.makeRingtone(sourceURL: src)
            DispatchQueue.main.async {
                self.setStatus(msg)
                if ok, let u = outURL {
                    NSWorkspace.shared.activateFileViewerSelecting([u])
                    self.refreshMediaList()
                    self.refreshFilesList()
                } else {
                    self.showAlert(title: "Ringtone Conversion Failed", message: msg)
                }
            }
        }
    }

    @objc func createVirtualLocationAction() {
        let alert = NSAlert()
        alert.messageText = "Generate Virtual Location (.gpx)"
        alert.informativeText = "Enter Location Name, Latitude, and Longitude (comma-separated, e.g. Apple Park, 37.3349, -122.0090):"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        field.stringValue = "Apple Park, 37.3349, -122.0090"
        alert.accessoryView = field
        alert.addButton(withTitle: "Generate GPX")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let parts = field.stringValue.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 3, let lat = Double(parts[1]), let lon = Double(parts[2]) else {
            showAlert(title: "Invalid Coordinates", message: "Use format: Name, Latitude, Longitude")
            return
        }
        let (ok, outURL, msg) = IMTDeviceBridge.shared.createVirtualLocationGPX(name: parts[0], lat: lat, lon: lon)
        setStatus(msg)
        if ok, let u = outURL {
            NSWorkspace.shared.activateFileViewerSelecting([u])
            refreshFilesList()
        }
    }

    @objc func openImageCaptureAction() {
        _ = IMTDeviceBridge.shared.runCommand("/usr/bin/open", args: ["-a", "Image Capture"], timeoutSec: 5)
        setStatus("Opened macOS Image Capture for full-speed USB DCIM photo/video import")
    }

    @objc func openFinderSyncAction() {
        _ = IMTDeviceBridge.shared.runCommand("/usr/bin/open", args: ["-a", "Finder"], timeoutSec: 5)
        setStatus("Opened macOS Finder — select your iPhone in the Finder sidebar to Sync or Restore")
    }

    @objc func openQuickTimeAction() {
        _ = IMTDeviceBridge.shared.runCommand("/usr/bin/open", args: ["-a", "QuickTime Player"], timeoutSec: 5)
        setStatus("Opened QuickTime Player — choose File -> New Movie Recording and select your iPhone")
    }

    @objc func openCrashLogsAction() {
        let dir = IMTConstants.crashLogsDir
        if FileManager.default.fileExists(atPath: dir.path) {
            NSWorkspace.shared.open(dir)
            setStatus("Opened MobileDevice Crash Logs in Finder")
        } else {
            _ = IMTDeviceBridge.shared.runCommand("/usr/bin/open", args: ["-a", "Console"], timeoutSec: 5)
            setStatus("Opened macOS Console for device diagnostics & crash logs")
        }
    }

    @objc func cleanCachesAction() {
        let msg = IMTDeviceBridge.shared.cleanTempCaches()
        setStatus(msg)
        showAlert(title: "Cache Cleanup Complete", message: msg)
    }

    @objc func rebootDeviceAction() {
        guard let d = selectedDevice else {
            showAlert(title: "No Device Connected", message: "Connect an iPhone or iPad via USB first.")
            return
        }
        let alert = NSAlert()
        alert.messageText = "Reboot \(d.name)?"
        alert.informativeText = "This sends a native restart command to the connected iOS device."
        alert.addButton(withTitle: "Reboot")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let (ok, msg) = IMTDeviceBridge.shared.rebootDevice(d)
            DispatchQueue.main.async {
                self.setStatus(msg)
                self.showAlert(title: ok ? "Rebooting Device" : "Reboot Notice", message: msg)
            }
        }
    }

    // MARK: - Live Syslog Actions

    @objc func startSyslogAction() {
        guard !isSyslogRunning else { return }
        isSyslogRunning = true
        syslogStartBtn.isEnabled = false
        syslogStopBtn.isEnabled = true
        setStatus("Streaming live macOS usbmuxd & Apple MobileDevice console logs...")
        IMTDeviceBridge.shared.startSyslogStream(
            onLine: { [weak self] text in
                guard let self else { return }
                self.syslogBuffer += text
                if self.syslogBuffer.count > 120_000 {
                    self.syslogBuffer = String(self.syslogBuffer.suffix(80_000))
                }
                self.renderSyslog()
            },
            onStopped: { [weak self] in
                self?.isSyslogRunning = false
                self?.syslogStartBtn.isEnabled = true
                self?.syslogStopBtn.isEnabled = false
            }
        )
    }

    @objc func stopSyslogAction() {
        IMTDeviceBridge.shared.stopSyslogStream()
        isSyslogRunning = false
        syslogStartBtn.isEnabled = true
        syslogStopBtn.isEnabled = false
        setStatus("Syslog stream stopped")
    }

    @objc func filterSyslogAction() { renderSyslog() }

    private func renderSyslog() {
        let q = syslogFilterField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let out: String
        if q.isEmpty {
            out = syslogBuffer
        } else {
            out = syslogBuffer.components(separatedBy: "\n").filter { $0.lowercased().contains(q) }.joined(separator: "\n")
        }
        syslogTextView.string = out
        syslogTextView.scrollToEndOfDocument(nil)
    }

    @objc func clearSyslogAction() {
        syslogBuffer = ""
        syslogTextView.string = ""
    }

    @objc func exportSyslogAction() {
        IMTConstants.ensureDirectories()
        let stamp = IMTConstants.isoTimestamp().replacingOccurrences(of: ":", with: "-").replacingOccurrences(of: " ", with: "_")
        let url = IMTConstants.exportsDir.appendingPathComponent("iMacTools_Syslog_\(stamp).txt")
        do {
            try syslogBuffer.write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            setStatus("Exported Syslog to \(url.lastPathComponent)")
        } catch {
            showAlert(title: "Export Failed", message: error.localizedDescription)
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    // MARK: - NSTableViewDataSource & NSTableViewDelegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        switch tableView.tag {
        case 200: return currentReport?.items.count ?? 0
        case 300: return filteredApps.count
        case 350: return mediaEntries.count
        case 400: return fileEntries.count
        case 500: return backupRecords.count
        default: return 0
        }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let colID = tableColumn?.identifier.rawValue ?? ""
        let text: String
        var color: NSColor = theme.textPrimary

        switch tableView.tag {
        case 200:
            guard let items = currentReport?.items, row >= 0 && row < items.count else { return nil }
            let item = items[row]
            switch colID {
            case "comp": text = item.component
            case "val": text = item.readValue
            case "status":
                text = item.status
                color = item.status == "Normal" ? theme.success : (item.status == "Attention" ? theme.warning : theme.accent)
            default: text = item.note; color = theme.textSecondary
            }
        case 300:
            guard row >= 0 && row < filteredApps.count else { return nil }
            let app = filteredApps[row]
            switch colID {
            case "name": text = app.name
            case "bundle": text = app.bundleID; color = theme.textSecondary
            case "ver": text = app.version
            default: text = app.appType
            }
        case 350:
            guard row >= 0 && row < mediaEntries.count else { return nil }
            let m = mediaEntries[row]
            switch colID {
            case "name": text = m.name
            case "cat": text = m.category; color = theme.accent
            case "size": text = IMTConstants.formatBytes(m.sizeBytes)
            default: text = m.modified; color = theme.textSecondary
            }
        case 400:
            guard row >= 0 && row < fileEntries.count else { return nil }
            let f = fileEntries[row]
            switch colID {
            case "name": text = (f.isDirectory ? "📁 " : "📄 ") + f.name
            case "type": text = f.isDirectory ? "Folder" : f.category
            case "size": text = f.isDirectory ? "—" : IMTConstants.formatBytes(f.sizeBytes)
            default: text = f.modified; color = theme.textSecondary
            }
        case 500:
            guard row >= 0 && row < backupRecords.count else { return nil }
            let b = backupRecords[row]
            switch colID {
            case "dev": text = b.deviceName
            case "ios": text = b.iosVersion
            case "size": text = b.sizeBytes > 0 ? IMTConstants.formatBytes(b.sizeBytes) : "Finder"
            case "date": text = b.createdAt
            default: text = b.status; color = theme.success
            }
        default:
            text = ""
        }

        let tf = NSTextField(labelWithString: text)
        tf.font = .systemFont(ofSize: 12, weight: colID == "status" ? .semibold : .regular)
        tf.textColor = color
        tf.lineBreakMode = .byTruncatingTail
        return tf
    }
}
