import AppKit
import Foundation
import UniformTypeIdentifiers

extension MVBMainWindowController: NSTableViewDataSource, NSTableViewDelegate {

    func wireActions() {
        vmTableView.dataSource = self
        vmTableView.delegate = self
        snapTableView.dataSource = self
        snapTableView.delegate = self

        // Right-click context menu on VM sidebar list
        let ctxMenu = NSMenu()
        ctxMenu.addItem(withTitle: "Start (Normal)", action: #selector(startNormalAction), keyEquivalent: "")
        ctxMenu.addItem(withTitle: "Start (Headless VNC)", action: #selector(startHeadlessAction), keyEquivalent: "")
        ctxMenu.addItem(NSMenuItem.separator())
        ctxMenu.addItem(withTitle: "Settings...", action: #selector(openSettingsAction), keyEquivalent: "")
        ctxMenu.addItem(withTitle: "Clone...", action: #selector(cloneVMAction), keyEquivalent: "")
        ctxMenu.addItem(withTitle: "Export Appliance...", action: #selector(exportApplianceAction), keyEquivalent: "")
        ctxMenu.addItem(withTitle: "Reveal VM Folder in Finder", action: #selector(revealVMFolderAction), keyEquivalent: "")
        ctxMenu.addItem(NSMenuItem.separator())
        ctxMenu.addItem(withTitle: "Delete VM...", action: #selector(deleteVMAction), keyEquivalent: "")
        for item in ctxMenu.items { item.target = self }
        vmTableView.menu = ctxMenu

        themeToggleBtn.target = self
        themeToggleBtn.action = #selector(toggleTheme)

        searchField.target = self
        searchField.action = #selector(searchChanged)

        sidebarNewBtn.target = self
        sidebarNewBtn.action = #selector(newVMAction)

        tbSettingsBtn.target = self
        tbSettingsBtn.action = #selector(openSettingsAction)
        tbStartBtn.target = self
        tbStartBtn.action = #selector(startVMAction)
        tbPauseBtn.target = self
        tbPauseBtn.action = #selector(pauseOrResumeAction)
        tbResetBtn.target = self
        tbResetBtn.action = #selector(resetVMAction)
        tbAcpiBtn.target = self
        tbAcpiBtn.action = #selector(acpiShutdownAction)
        tbForceOffBtn.target = self
        tbForceOffBtn.action = #selector(forcePowerOffAction)
        tbCloneBtn.target = self
        tbCloneBtn.action = #selector(cloneVMAction)
        tbMediaBtn.target = self
        tbMediaBtn.action = #selector(openMediaManagerAction)
        tbQmpBtn.target = self
        tbQmpBtn.action = #selector(openQMPConsoleAction)
        tbDeleteBtn.target = self
        tbDeleteBtn.action = #selector(deleteVMAction)

        heroStartBtn.target = self
        heroStartBtn.action = #selector(startVMAction)
        heroSettingsBtn.target = self
        heroSettingsBtn.action = #selector(openSettingsAction)
        heroMountISOBtn.target = self
        heroMountISOBtn.action = #selector(mountISOAction)
        heroEjectISOBtn.target = self
        heroEjectISOBtn.action = #selector(ejectISOAction)
        heroVNCBtn.target = self
        heroVNCBtn.action = #selector(openVNCAction)

        snapTakeBtn.target = self
        snapTakeBtn.action = #selector(takeSnapshotAction)
        snapRestoreBtn.target = self
        snapRestoreBtn.action = #selector(restoreSnapshotAction)
        snapDeleteBtn.target = self
        snapDeleteBtn.action = #selector(deleteSnapshotAction)

        logsRefreshBtn.target = self
        logsRefreshBtn.action = #selector(refreshLogsAction)
        logsClearBtn.target = self
        logsClearBtn.action = #selector(clearLogsAction)
        logsQmpBtn.target = self
        logsQmpBtn.action = #selector(openQMPConsoleAction)

        tabPill.onSelect = { [weak self] idx in
            self?.switchTab(to: idx)
        }
        manager.onAsyncStateChange = { [weak self] in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.reloadVMList(selectID: self.selectedVMID)
            }
        }
    }

    func startPollingTimer() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if self.manager.pollRunningVMs() {
                self.reloadVMList(selectID: self.selectedVMID)
            }
        }
    }

    var currentVM: VMConfig? {
        guard let id = selectedVMID else { return nil }
        return vms.first { $0.id == id } ?? manager.getVM(id: id)
    }

    func setStatus(_ text: String) {
        statusLabel.stringValue = text
    }

    func reloadVMList(selectID: String?) {
        let query = searchField.stringValue
        vms = manager.listVMs(search: query)

        let targetID = selectID ?? selectedVMID
        if let id = targetID, let idx = vms.firstIndex(where: { $0.id == id }) {
            selectedVMID = id
            vmTableView.reloadData()
            vmTableView.selectRowIndexes(IndexSet(integer: idx), byExtendingSelection: false)
        } else if !vms.isEmpty {
            selectedVMID = vms[0].id
            vmTableView.reloadData()
            vmTableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        } else {
            selectedVMID = nil
            vmTableView.reloadData()
        }
        refreshSelectedVMUI()
        refreshHostFooter()
    }

    func refreshHostFooter() {
        let c = manager.caps
        let freeGB = MVBConstants.hostFreeDiskGB()
        hostFooterLabel.stringValue = "Host: \(c.hostArch) • \(c.cpuCount) CPUs • \(c.ramMB / 1024) GB RAM • \(freeGB) GB Free\nApple Virtualization Ready"
    }

    func refreshSelectedVMUI() {
        guard let vm = currentVM else {
            heroOSIconView.image = MVBImageIO.loadAppIcon(maxPixelSize: 64)
            heroNameLabel.stringValue = "No Virtual Machine Selected"
            heroSubLabel.stringValue = "Click '+ New Virtual Machine' to create your first ARM64 or x86_64 guest."
            heroStateBadge.text = "No VM"
            heroStateBadge.colorProvider = { MVBTheme.textSecondary }
            heroStateBadge.refreshStyle()
            updateActionButtonsState(vm: nil)
            rebuildDetailsCards()
            reloadSnapshots()
            reloadLogs()
            return
        }

        let iconName = MVBConstants.osIconName(for: vm.osFamily)
        heroOSIconView.image = MVBImageIO.loadIcon(named: iconName, maxPixelSize: 64) ?? MVBImageIO.loadAppIcon(maxPixelSize: 64)
        heroNameLabel.stringValue = vm.name
        heroSubLabel.stringValue = "\(vm.osVersion) • \(vm.architecture) • \(vm.ramMB) MB RAM • \(vm.cpus) vCPUs"
        heroStateBadge.text = vm.state
        heroStateBadge.colorProvider = { MVBTheme.stateColor(vm.state) }
        heroStateBadge.refreshStyle()

        updateActionButtonsState(vm: vm)
        rebuildDetailsCards()
        if tabPill.selectedIndex == 1 { reloadSnapshots() }
        if tabPill.selectedIndex == 2 { reloadLogs() }
    }

    private func updateActionButtonsState(vm: VMConfig?) {
        let hasVM = vm != nil
        let isRunning = vm?.state == "Running"
        let isPaused = vm?.state == "Paused"
        let active = isRunning || isPaused

        tbSettingsBtn.isEnabled = hasVM && !active
        tbStartBtn.isEnabled = hasVM && !active
        tbPauseBtn.isEnabled = hasVM && active
        tbPauseBtn.title = isPaused ? "Resume" : "Pause"
        tbPauseBtn.updateAppearance()
        tbResetBtn.isEnabled = hasVM && active
        tbAcpiBtn.isEnabled = hasVM && active
        tbForceOffBtn.isEnabled = hasVM && active
        tbCloneBtn.isEnabled = hasVM && !active
        tbQmpBtn.isEnabled = hasVM && active
        tbDeleteBtn.isEnabled = hasVM

        heroStartBtn.isEnabled = hasVM && !active
        heroVNCBtn.isEnabled = hasVM && active
        heroSettingsBtn.isEnabled = hasVM && !active
        heroMountISOBtn.isEnabled = hasVM && !active
        heroEjectISOBtn.isEnabled = hasVM && !active && !(vm?.isoPath.isEmpty ?? true)
    }

    // MARK: - 2-Column Modern Bento Details Cards

    func rebuildDetailsCards() {
        for v in detailsStack.arrangedSubviews {
            detailsStack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }

        guard let vm = currentVM else {
            let empty = makeBentoCard(
                title: "Welcome to MacVBox",
                rows: [
                    ("Quick Start", "Click '+ New Virtual Machine' in the left sidebar to create an ARM64 (Apple Silicon HVF) or x86_64 guest."),
                    ("Native Engine", "Apple Virtualization.framework is built in and ready — zero QEMU or Homebrew installation required.")
                ]
            )
            detailsStack.addArrangedSubview(empty)
            empty.widthAnchor.constraint(equalTo: detailsStack.widthAnchor).isActive = true
            return
        }

        let accel = MVBQEMUBackend.resolveAccelerator(vm: vm, caps: manager.caps).uppercased()
        let vmDir = (vm.vmFolder as NSString).appendingPathComponent(vm.name)

        let generalCard = makeBentoCard(
            title: "General",
            rows: [
                ("Name", vm.name),
                ("Operating System", "\(vm.osFamily) — \(vm.osVersion)"),
                ("Architecture", vm.architecture),
                ("VM Folder", vmDir),
                ("Description", vm.description.isEmpty ? "—" : vm.description)
            ],
            trailingAction: ("Reveal Folder", #selector(revealVMFolderAction))
        )

        let systemCard = makeBentoCard(
            title: "System & Virtualization",
            rows: [
                ("Base Memory", "\(vm.ramMB) MB"),
                ("Processors", "\(vm.cpus) vCPUs"),
                ("Accelerator", "\(vm.accelerator) (Resolved: \(accel))"),
                ("Firmware", vm.uefiEnabled ? "UEFI (pflash + NVRAM)" : "Legacy BIOS"),
                ("Chipset / Boot", "\(vm.chipset) • Boot order: \(vm.bootOrder)")
            ]
        )

        let displayCard = makeBentoCard(
            title: "Display & Audio",
            rows: [
                ("Graphics", "\(vm.displayController) (\(vm.vramMB) MB VRAM)"),
                ("HiDPI Retina", vm.hiDPIRetina ? "Enabled (Cocoa Retina)" : "Disabled"),
                ("Headless VNC", "127.0.0.1:\(vm.vncPort)"),
                ("Audio", vm.audioEnabled ? "CoreAudio (intel-hda / hda-duplex)" : "Disabled")
            ]
        )

        let diskLines = vm.disks.isEmpty
            ? "No virtual disks attached"
            : vm.disks.map { "\($0.bus.uppercased()) (\($0.diskFormat)): \($0.path)" }.joined(separator: "\n")
        let storageCard = makeBentoCard(
            title: "Storage & Optical Media",
            rows: [
                ("Hard Disks", diskLines),
                ("Boot ISO", vm.isoPath.isEmpty ? "Empty (No ISO mounted)" : vm.isoPath)
            ],
            trailingAction: ("Mount ISO...", #selector(mountISOAction))
        )

        let nic = vm.networkAdapters.first
        let pfDesc: String
        if let rules = nic?.portForwards, !rules.isEmpty {
            pfDesc = rules.map { "\($0.protocolType.uppercased()) \($0.hostIP):\($0.hostPort) → :\($0.guestPort)" }.joined(separator: ", ")
        } else {
            pfDesc = "None"
        }
        let netCard = makeBentoCard(
            title: "Network & Ports",
            rows: [
                ("Adapter 1", (nic?.enabled ?? false) ? "\(nic?.mode ?? "NAT") • \(nic?.model ?? "virtio-net-pci")" : "Disabled"),
                ("MAC Address", nic?.macAddress ?? "—"),
                ("NAT Forwards", pfDesc)
            ]
        )

        let sharedCard = makeBentoCard(
            title: "USB, Serial & Shared Folders",
            rows: [
                ("USB Controller", vm.usbEnabled ? vm.usbController : "Disabled"),
                ("Serial Console", vm.serialEnabled ? "Enabled (Logged to runtime/)" : "Disabled"),
                ("9p Shares", vm.sharedFolders.isEmpty ? "None configured" : vm.sharedFolders.map { "\($0.name) → \($0.hostPath)" }.joined(separator: "\n"))
            ]
        )

        let mode = (tbStartModePopup.titleOfSelectedItem ?? "Normal").lowercased()
        let previewCmd = manager.previewCommand(vm: vm, mode: mode)
        let cmdCard = makeBentoCard(
            title: "Virtualization Engine & Runtime",
            rows: [("Command", previewCmd)],
            monospaceValue: true,
            trailingAction: ("Copy Command", #selector(copyQEMUCommandAction))
        )

        let row1 = makeBentoPair(generalCard, systemCard)
        let row2 = makeBentoPair(displayCard, storageCard)
        let row3 = makeBentoPair(netCard, sharedCard)

        for item in [row1, row2, row3, cmdCard] {
            detailsStack.addArrangedSubview(item)
            item.widthAnchor.constraint(equalTo: detailsStack.widthAnchor).isActive = true
        }
    }

    // MARK: - Snapshots, Logs & Host Info

    func reloadSnapshots() {
        if let id = selectedVMID {
            currentSnapshots = manager.listSnapshots(vmID: id)
        } else {
            currentSnapshots = []
        }
        snapTableView.reloadData()
    }

    func reloadLogs() {
        guard let vm = currentVM else {
            logsTextView.string = "Select a virtual machine to inspect activity, QEMU runtime, and serial console logs."
            return
        }
        let activity = manager.listLogs(vmID: vm.id).map { "[\($0.timestamp)] [\($0.level)] \($0.message)" }.joined(separator: "\n")
        let runtime = manager.readRuntimeLog(vmID: vm.id)
        let serial = manager.readSerialLog(vmID: vm.id)

        var combined = "=== Activity Log (\(vm.name)) ===\n"
        combined += activity.isEmpty ? "(No activity logged yet)\n" : "\(activity)\n"
        combined += "\n=== QEMU Runtime Output ===\n"
        combined += runtime.isEmpty ? "(No runtime output)\n" : "\(runtime)\n"
        combined += "\n=== Serial Console Output ===\n"
        combined += serial.isEmpty ? "(No serial output)\n" : "\(serial)\n"
        logsTextView.string = combined
    }

    func rebuildHostInfoCards() {
        for v in hostInfoStack.arrangedSubviews {
            hostInfoStack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }
        let c = manager.refreshCapabilities()
        let hostCard = makeBentoCard(
            title: "macOS Host Hardware & Hypervisor",
            rows: [
                ("Operating System", c.osName),
                ("Host Architecture", c.hostArch),
                ("Physical Memory", "\(c.ramMB) MB (\(c.ramMB / 1024) GB)"),
                ("Logical CPUs", "\(c.cpuCount)"),
                ("Apple Hypervisor (HVF)", c.hvfSupported ? "Supported & Available" : "Not Available")
            ],
            trailingAction: ("Host Preferences...", #selector(openHostPrefsAction))
        )
        let qemuCard = makeBentoCard(
            title: "Apple Native Virtualization Engine",
            rows: [
                ("Primary Engine", "Apple Virtualization.framework (Built-in, Zero Dependencies)"),
                ("Live Display", "Native VZVirtualMachineView + VirtioGPU Retina"),
                ("Disk & Snapshots", "Instant Sparse .img Disks + APFS Copy-on-Write Snapshots"),
                ("Shared Folders", "Native VirtioFS (mount -t virtiofs <tag> /mnt/shared)"),
                ("Optional QEMU", c.qemuAarch64 ?? c.qemuX86 ?? "Not installed (Optional — not needed for native VMs)")
            ],
            trailingAction: ("Refresh", #selector(refreshAllAction))
        )
        let pair = makeBentoPair(hostCard, qemuCard)
        hostInfoStack.addArrangedSubview(pair)
        pair.widthAnchor.constraint(equalTo: hostInfoStack.widthAnchor).isActive = true
    }

    func rebuildGuidesCards() {
        for v in guidesStack.arrangedSubviews {
            guidesStack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }
        let g1 = makeBentoCard(
            title: "1. Apple Silicon & QEMU Prerequisites",
            rows: [
                ("Install QEMU", "brew install qemu"),
                ("Apple HVF", "Enabled automatically when VM architecture matches your Mac (ARM64 on Apple Silicon, x86_64 on Intel)."),
                ("UEFI Firmware", "Homebrew QEMU bundles edk2-aarch64-code.fd & edk2-x86_64-code.fd; MacVBox auto-detects and creates per-VM NVRAM copies.")
            ]
        )
        let g2 = makeBentoCard(
            title: "2. Linux (Ubuntu / Debian / Fedora / Kali)",
            rows: [
                ("Recommended", "Choose ARM64 preset on Apple Silicon for native HVF speed (2–4 vCPUs, 2048–4096 MB RAM, virtio-gpu, virtio disk)."),
                ("Install Flow", "Attach the ARM64 .iso via 'Mount ISO', start the VM, complete OS setup, then click 'Eject ISO' so it boots from disk.")
            ]
        )
        let g3 = makeBentoCard(
            title: "3. Shared Folders (9p / virtfs) Inside Linux",
            rows: [
                ("Add Share", "Open VM Settings → Shared Folders → '+ Add Shared Folder...' and pick any macOS folder (e.g. tag 'Projects')."),
                ("Mount Command", "sudo mkdir -p /mnt/shared && sudo mount -t 9p -o trans=virtio,version=9p2000.L Projects /mnt/shared")
            ]
        )
        let g4 = makeBentoCard(
            title: "4. NAT Port Forwarding & Headless VNC",
            rows: [
                ("SSH Forward", "In Settings → Network, add 'tcp:2222->22' then connect from macOS Terminal with: ssh -p 2222 user@127.0.0.1"),
                ("Headless VNC", "Select 'Headless' in the toolbar and click Start; connect via macOS Screen Sharing to vnc://127.0.0.1:5900.")
            ]
        )
        let p1 = makeBentoPair(g1, g2)
        let p2 = makeBentoPair(g3, g4)
        for p in [p1, p2] {
            guidesStack.addArrangedSubview(p)
            p.widthAnchor.constraint(equalTo: guidesStack.widthAnchor).isActive = true
        }
    }

    // MARK: - Table DataSource & Delegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        if tableView === vmTableView { return vms.count }
        if tableView === snapTableView { return currentSnapshots.count }
        return 0
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        if tableView === vmTableView {
            guard row < vms.count else { return nil }
            let vm = vms[row]
            let isSelected = (vm.id == selectedVMID)

            let card = MVBSurfaceView(frame: NSRect(x: 0, y: 0, width: 206, height: 60))
            card.cornerRadiusValue = 12
            card.borderWidthValue = isSelected ? 1.8 : 1.0
            card.fillColorProvider = {
                isSelected
                    ? MVBTheme.accent.withAlphaComponent(MVBTheme.isDark ? 0.22 : 0.12)
                    : MVBTheme.cardBg
            }
            card.borderColorProvider = {
                isSelected ? MVBTheme.accent : MVBTheme.border
            }
            card.refreshTheme()

            let icon = NSImageView()
            icon.translatesAutoresizingMaskIntoConstraints = false
            icon.imageScaling = .scaleProportionallyUpOrDown
            icon.image = MVBImageIO.loadIcon(named: MVBConstants.osIconName(for: vm.osFamily), maxPixelSize: 48) ?? MVBImageIO.loadAppIcon(maxPixelSize: 48)
            card.addSubview(icon)

            let nameLbl = NSTextField(labelWithString: vm.name)
            nameLbl.font = NSFont.systemFont(ofSize: 13.5, weight: .bold)
            nameLbl.textColor = MVBTheme.textPrimary
            nameLbl.lineBreakMode = .byTruncatingTail

            let subLbl = NSTextField(labelWithString: "\(vm.architecture) • \(vm.ramMB)MB • \(vm.cpus) CPU")
            subLbl.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
            subLbl.textColor = MVBTheme.textSecondary
            subLbl.lineBreakMode = .byTruncatingTail

            let textStack = NSStackView(views: [nameLbl, subLbl])
            textStack.orientation = .vertical
            textStack.alignment = .leading
            textStack.spacing = 3
            textStack.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(textStack)

            let badge = MVBBadgeLabel(text: vm.state, colorProvider: { MVBTheme.stateColor(vm.state) })
            badge.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(badge)

            NSLayoutConstraint.activate([
                icon.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
                icon.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                icon.widthAnchor.constraint(equalToConstant: 36),
                icon.heightAnchor.constraint(equalToConstant: 36),

                textStack.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 12),
                textStack.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                textStack.trailingAnchor.constraint(lessThanOrEqualTo: badge.leadingAnchor, constant: -8),

                badge.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
                badge.centerYAnchor.constraint(equalTo: card.centerYAnchor)
            ])
            return card
        }

        if tableView === snapTableView {
            guard row < currentSnapshots.count, let colID = tableColumn?.identifier.rawValue else { return nil }
            let s = currentSnapshots[row]
            let txt: String
            switch colID {
            case "name": txt = s.name
            case "desc": txt = s.description.isEmpty ? "—" : s.description
            case "disk": txt = (s.diskPath as NSString).lastPathComponent
            default: txt = s.createdAt
            }
            let lbl = NSTextField(labelWithString: txt)
            lbl.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
            lbl.textColor = MVBTheme.textPrimary
            lbl.lineBreakMode = .byTruncatingMiddle
            return lbl
        }
        return nil
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let tv = notification.object as? NSTableView, tv === vmTableView else { return }
        let row = tv.selectedRow
        let newID = (row >= 0 && row < vms.count) ? vms[row].id : nil
        if newID != selectedVMID {
            selectedVMID = newID
            vmTableView.reloadData()
            if row >= 0 {
                vmTableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            }
            refreshSelectedVMUI()
        }
    }

    // MARK: - Actions

    @objc func toggleTheme() {
        MVBTheme.isDark.toggle()
        manager.storage.updateSettings { $0.darkMode = MVBTheme.isDark }
        applyTheme()
        setStatus("Switched to \(MVBTheme.isDark ? "Dark" : "Light") appearance")
    }

    @objc func searchChanged() {
        reloadVMList(selectID: selectedVMID)
    }

    @objc func newVMAction() {
        let dialog = MVBNewVMDialog(defaultFolder: manager.storage.getSettings().defaultVMFolder)
        guard let res = dialog.runModal() else { return }
        do {
            let created = try manager.createVM(
                config: res.config,
                diskMode: res.diskMode,
                newDiskSizeGB: res.diskSizeGB,
                newDiskFormat: res.diskFormat,
                newDiskBus: res.diskBus,
                existingDiskPath: res.existingDiskPath
            )
            reloadVMList(selectID: created.id)
            setStatus("Created virtual machine '\(created.name)'")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "Create VM Failed", message: error.localizedDescription)
        }
    }

    @objc func openSettingsAction() {
        guard let vm = currentVM else { return }
        let dialog = MVBVMSettingsDialog(vm: vm)
        guard let updated = dialog.runModal() else { return }
        do {
            let saved = try manager.updateVM(updated)
            reloadVMList(selectID: saved.id)
            setStatus("Saved settings for '\(saved.name)'")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "Save Settings Failed", message: error.localizedDescription)
        }
    }

    @objc func startVMAction() {
        let mode = (tbStartModePopup.titleOfSelectedItem ?? "Normal").lowercased()
        launchSelectedVM(mode: mode)
    }

    @objc func startNormalAction() { launchSelectedVM(mode: "normal") }
    @objc func startHeadlessAction() { launchSelectedVM(mode: "headless") }
    @objc func startDetachableAction() { launchSelectedVM(mode: "detachable") }

    private func launchSelectedVM(mode: String) {
        guard let vm = currentVM else { return }
        do {
            try manager.startVM(id: vm.id, mode: mode)
            reloadVMList(selectID: vm.id)
            setStatus("Started '\(vm.name)' (\(mode) mode)")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "Failed to Start VM", message: error.localizedDescription)
        }
    }

    @objc func pauseOrResumeAction() {
        guard let vm = currentVM else { return }
        do {
            if vm.state == "Paused" {
                try manager.resumeVM(id: vm.id)
                setStatus("Resumed '\(vm.name)'")
            } else {
                try manager.pauseVM(id: vm.id)
                setStatus("Paused '\(vm.name)'")
            }
            reloadVMList(selectID: vm.id)
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "QMP Action Failed", message: error.localizedDescription)
        }
    }

    @objc func resetVMAction() {
        guard let vm = currentVM else { return }
        do {
            try manager.resetVM(id: vm.id)
            setStatus("Sent reset signal to '\(vm.name)'")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "Reset Failed", message: error.localizedDescription)
        }
    }

    @objc func acpiShutdownAction() {
        guard let vm = currentVM else { return }
        do {
            try manager.acpiShutdown(id: vm.id)
            setStatus("Sent ACPI shutdown signal to '\(vm.name)'")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "ACPI Shutdown Failed", message: error.localizedDescription)
        }
    }

    @objc func forcePowerOffAction() {
        guard let vm = currentVM else { return }
        do {
            try manager.forcePowerOff(id: vm.id)
            reloadVMList(selectID: vm.id)
            setStatus("Force powered off '\(vm.name)'")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "Force Power Off Failed", message: error.localizedDescription)
        }
    }

    @objc func cloneVMAction() {
        guard let vm = currentVM else { return }
        let dialog = MVBCloneVMDialog(sourceName: vm.name)
        guard let res = dialog.runModal() else { return }
        do {
            let cloned = try manager.cloneVM(
                sourceID: vm.id,
                newName: res.newName,
                linkedClone: res.linkedClone,
                regenerateMACs: res.regenerateMACs
            )
            reloadVMList(selectID: cloned.id)
            setStatus("Cloned '\(vm.name)' → '\(cloned.name)'")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "Clone Failed", message: error.localizedDescription)
        }
    }

    @objc func openMediaManagerAction() {
        let dialog = MVBMediaManagerDialog(manager: manager)
        dialog.runModal()
    }

    @objc func openQMPConsoleAction() {
        guard let vm = currentVM else { return }
        let dialog = MVBQMPConsoleDialog(manager: manager, vm: vm)
        dialog.runModal()
    }

    @objc func deleteVMAction() {
        guard let vm = currentVM else { return }
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "Delete '\(vm.name)'?"
        alert.informativeText = "Choose whether to remove only the VM registration or also delete its virtual disk files from disk."
        alert.addButton(withTitle: "Remove Only")
        alert.addButton(withTitle: "Delete All Files")
        alert.addButton(withTitle: "Cancel")
        let resp = alert.runModal()
        if resp == .alertThirdButtonReturn { return }
        let deleteFiles = (resp == .alertSecondButtonReturn)
        do {
            try manager.deleteVM(id: vm.id, deleteFiles: deleteFiles)
            reloadVMList(selectID: nil)
            setStatus("Deleted '\(vm.name)'")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "Delete Failed", message: error.localizedDescription)
        }
    }

    @objc func mountISOAction() {
        guard let vm = currentVM else { return }
        guard let path = MVBDialogStyle.browseFile(title: "Mount Boot ISO", extensions: ["iso", "img"]) else { return }
        do {
            let updated = try manager.mountISO(id: vm.id, isoPath: path)
            reloadVMList(selectID: updated.id)
            setStatus("Mounted \((path as NSString).lastPathComponent)")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "Mount ISO Failed", message: error.localizedDescription)
        }
    }

    @objc func ejectISOAction() {
        guard let vm = currentVM else { return }
        do {
            let updated = try manager.ejectISO(id: vm.id)
            reloadVMList(selectID: updated.id)
            setStatus("Ejected ISO from '\(vm.name)'")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "Eject ISO Failed", message: error.localizedDescription)
        }
    }

    @objc func revealVMFolderAction() {
        guard let vm = currentVM else { return }
        let vmDir = (vm.vmFolder as NSString).appendingPathComponent(vm.name)
        let target = FileManager.default.fileExists(atPath: vmDir) ? vmDir : vm.vmFolder
        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: target)
    }

    @objc func copyQEMUCommandAction() {
        guard let vm = currentVM else { return }
        let mode = (tbStartModePopup.titleOfSelectedItem ?? "Normal").lowercased()
        let cmd = manager.previewCommand(vm: vm, mode: mode)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cmd, forType: .string)
        setStatus("Copied QEMU command to clipboard")
    }

    @objc func takeSnapshotAction() {
        guard let vm = currentVM else { return }
        let dialog = MVBSnapshotDialog()
        guard let (name, desc) = dialog.runModal() else { return }
        do {
            _ = try manager.takeSnapshot(vmID: vm.id, name: name, description: desc)
            reloadSnapshots()
            setStatus("Took snapshot '\(name)'")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "Snapshot Failed", message: error.localizedDescription)
        }
    }

    @objc func restoreSnapshotAction() {
        guard let vm = currentVM else { return }
        let row = snapTableView.selectedRow
        guard row >= 0, row < currentSnapshots.count else { return }
        let snap = currentSnapshots[row]
        do {
            try manager.restoreSnapshot(vmID: vm.id, snapshot: snap)
            setStatus("Restored snapshot '\(snap.name)'")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "Restore Failed", message: error.localizedDescription)
        }
    }

    @objc func deleteSnapshotAction() {
        guard let vm = currentVM else { return }
        let row = snapTableView.selectedRow
        guard row >= 0, row < currentSnapshots.count else { return }
        let snap = currentSnapshots[row]
        do {
            try manager.deleteSnapshot(vmID: vm.id, snapshot: snap)
            reloadSnapshots()
            setStatus("Deleted snapshot '\(snap.name)'")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "Delete Snapshot Failed", message: error.localizedDescription)
        }
    }

    @objc func refreshLogsAction() {
        reloadLogs()
        setStatus("Refreshed logs")
    }

    @objc func clearLogsAction() {
        guard let vm = currentVM else { return }
        manager.clearLogs(vmID: vm.id)
        reloadLogs()
        setStatus("Cleared activity log for '\(vm.name)'")
    }

    @objc func openHostPrefsAction() {
        let dialog = MVBHostPrefsDialog(settings: manager.storage.getSettings())
        guard let updated = dialog.runModal() else { return }
        manager.storage.updateSettings { $0 = updated }
        MVBTheme.isDark = updated.darkMode
        _ = manager.refreshCapabilities()
        applyTheme()
        setStatus("Updated host preferences")
    }

    @objc func exportApplianceAction() {
        guard let vm = currentVM else { return }
        let panel = NSSavePanel()
        panel.title = "Export VM Appliance"
        panel.nameFieldStringValue = "\(vm.name).mvbox"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try manager.exportAppliance(vmID: vm.id, to: url)
                setStatus("Exported appliance to \(url.lastPathComponent)")
            } catch {
                MVBDialogStyle.showAlert(in: window, title: "Export Failed", message: error.localizedDescription)
            }
        }
    }

    @objc func importApplianceAction() {
        guard let path = MVBDialogStyle.browseFile(title: "Import VM Appliance", extensions: ["mvbox", "json"]) else { return }
        do {
            let imported = try manager.importAppliance(from: URL(fileURLWithPath: path))
            reloadVMList(selectID: imported.id)
            setStatus("Imported appliance '\(imported.name)'")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "Import Failed", message: error.localizedDescription)
        }
    }

    @objc func refreshAllAction() {
        _ = manager.refreshCapabilities()
        reloadVMList(selectID: selectedVMID)
        setStatus("Refreshed VM list and host capabilities")
    }

    @objc func openVNCAction() {
        guard let vm = currentVM else { return }
        if let url = URL(string: "vnc://127.0.0.1:\(vm.vncPort)") {
            NSWorkspace.shared.open(url)
            setStatus("Opening macOS Screen Sharing for vnc://127.0.0.1:\(vm.vncPort)")
        }
    }

    @objc func installQEMUAction() {
        let scriptPath = "/tmp/macvbox_install_qemu.command"
        let scriptBody = """
        #!/usr/bin/env bash
        set -e
        export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
        if ! command -v brew >/dev/null 2>&1; then
            echo "→ Installing Homebrew..."
            /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
            export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
        fi
        echo "→ Installing QEMU..."
        brew install qemu
        echo ""
        echo "✓ QEMU installed! Return to MacVBox and press Cmd+R to refresh."
        """
        do {
            try scriptBody.write(toFile: scriptPath, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptPath)
            NSWorkspace.shared.open(URL(fileURLWithPath: scriptPath))
            setStatus("Opened Terminal to install QEMU via Homebrew")
        } catch {
            MVBDialogStyle.showAlert(in: window, title: "Install QEMU Failed", message: error.localizedDescription)
        }
    }

    @objc func showAboutAction() {
        MVBAboutDialog.show(in: window)
    }
}
