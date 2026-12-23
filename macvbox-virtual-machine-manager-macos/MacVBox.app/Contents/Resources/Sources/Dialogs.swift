import AppKit
import Foundation
import UniformTypeIdentifiers

// MARK: - Shared Dialog Helpers

enum MVBDialogStyle {
    static func applyAppearance(to window: NSWindow) {
        window.appearance = NSAppearance(named: MVBTheme.isDark ? .darkAqua : .aqua)
        window.backgroundColor = MVBTheme.windowBg
    }

    static func makeLabel(_ text: String, size: CGFloat = 12, weight: NSFont.Weight = .medium, secondary: Bool = false) -> NSTextField {
        let lbl = NSTextField(labelWithString: text)
        lbl.font = NSFont.systemFont(ofSize: size, weight: weight)
        lbl.textColor = secondary ? MVBTheme.textSecondary : MVBTheme.textPrimary
        lbl.translatesAutoresizingMaskIntoConstraints = false
        return lbl
    }

    static func makeInput(_ value: String = "", placeholder: String = "", width: CGFloat? = nil) -> NSTextField {
        let tf = NSTextField(string: value)
        tf.placeholderString = placeholder
        tf.font = NSFont.systemFont(ofSize: 12.5)
        tf.textColor = MVBTheme.textPrimary
        tf.backgroundColor = MVBTheme.inputBg
        tf.isBezeled = true
        tf.bezelStyle = .roundedBezel
        tf.translatesAutoresizingMaskIntoConstraints = false
        if let w = width {
            tf.widthAnchor.constraint(equalToConstant: w).isActive = true
        }
        return tf
    }

    static func makePopup(_ items: [String], selected: String? = nil, width: CGFloat? = nil) -> NSPopUpButton {
        let pop = NSPopUpButton(frame: .zero, pullsDown: false)
        pop.addItems(withTitles: items)
        if let sel = selected, items.contains(sel) {
            pop.selectItem(withTitle: sel)
        }
        pop.font = NSFont.systemFont(ofSize: 12.5)
        pop.translatesAutoresizingMaskIntoConstraints = false
        if let w = width {
            pop.widthAnchor.constraint(equalToConstant: w).isActive = true
        }
        return pop
    }

    static func makeCheckbox(_ title: String, checked: Bool) -> NSButton {
        let cb = NSButton(checkboxWithTitle: title, target: nil, action: nil)
        cb.state = checked ? .on : .off
        cb.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        cb.translatesAutoresizingMaskIntoConstraints = false
        return cb
    }

    static func showAlert(in window: NSWindow?, title: String, message: String, style: NSAlert.Style = .warning) {
        let alert = NSAlert()
        alert.alertStyle = style
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        if let win = window {
            alert.beginSheetModal(for: win, completionHandler: nil)
        } else {
            alert.runModal()
        }
    }

    static func browseFile(title: String, extensions: [String], directoriesOnly: Bool = false) -> String? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseFiles = !directoriesOnly
        panel.canChooseDirectories = directoriesOnly
        panel.allowsMultipleSelection = false
        if !directoriesOnly && !extensions.isEmpty {
            panel.allowedContentTypes = extensions.compactMap { UTType(filenameExtension: $0) }
        }
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
}

final class MVBModalCloseGuard: NSObject, NSWindowDelegate {
    private weak var panel: NSPanel?
    init(panel: NSPanel) {
        self.panel = panel
        super.init()
        panel.delegate = self
    }
    func windowWillClose(_ notification: Notification) {
        if let p = panel, NSApp.modalWindow === p {
            NSApp.stopModal(withCode: .cancel)
        }
    }
}

// MARK: - 1. New VM Wizard Dialog

final class MVBNewVMDialog: NSObject {
    struct Result {
        let config: VMConfig
        let diskMode: String
        let diskSizeGB: Double
        let diskFormat: String
        let diskBus: String
        let existingDiskPath: String
    }

    private let panel: NSPanel
    private let nameField: NSTextField
    private let folderField: NSTextField
    private let familyPopup: NSPopUpButton
    private let versionPopup: NSPopUpButton
    private let archPopup: NSPopUpButton
    private let ramField: NSTextField
    private let cpuField: NSTextField
    private let accelPopup: NSPopUpButton
    private let uefiCheck: NSButton
    private let diskModePopup: NSPopUpButton
    private let diskSizeField: NSTextField
    private let diskFormatPopup: NSPopUpButton
    private let diskBusPopup: NSPopUpButton
    private let existingDiskField: NSTextField
    private let isoField: NSTextField
    private var result: Result?

    init(defaultFolder: String) {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 590),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = "Create New Virtual Machine"
        MVBDialogStyle.applyAppearance(to: panel)

        nameField = MVBDialogStyle.makeInput("Ubuntu ARM64", placeholder: "VM Name")
        folderField = MVBDialogStyle.makeInput(defaultFolder, placeholder: "VM Storage Folder")
        familyPopup = MVBDialogStyle.makePopup(MVBConstants.osFamilies, selected: "Linux")
        versionPopup = MVBDialogStyle.makePopup([], selected: nil)
        archPopup = MVBDialogStyle.makePopup(MVBConstants.validArchitectures, selected: MVBConstants.hostArch())
        ramField = MVBDialogStyle.makeInput("2048", placeholder: "MB", width: 110)
        cpuField = MVBDialogStyle.makeInput("2", placeholder: "vCPUs", width: 80)
        accelPopup = MVBDialogStyle.makePopup(MVBConstants.validAccelerators, selected: "auto", width: 110)
        uefiCheck = MVBDialogStyle.makeCheckbox("Enable UEFI Firmware (Recommended for ARM64 & Modern OS)", checked: true)
        diskModePopup = MVBDialogStyle.makePopup(["Create a new virtual hard disk", "Use an existing virtual hard disk", "Do not add a virtual hard disk"], selected: "Create a new virtual hard disk")
        diskSizeField = MVBDialogStyle.makeInput("25", placeholder: "GB", width: 90)
        diskFormatPopup = MVBDialogStyle.makePopup(MVBConstants.validDiskFormats, selected: "raw", width: 100)
        diskBusPopup = MVBDialogStyle.makePopup(MVBConstants.validDiskBuses, selected: "virtio", width: 100)
        existingDiskField = MVBDialogStyle.makeInput("", placeholder: "Select existing .qcow2 / .vdi / .vmdk / .raw")
        isoField = MVBDialogStyle.makeInput("", placeholder: "Optional installer .iso image")

        super.init()
        buildUI()
        populateVersions()
        applySelectedPreset()
    }

    private func buildUI() {
        guard let content = panel.contentView else { return }
        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 12
        root.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(root)

        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            root.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -18)
        ])

        let header = MVBDialogStyle.makeLabel("Configure Name, Operating System, Hardware & Storage", size: 14, weight: .bold)
        root.addArrangedSubview(header)

        func addRow(_ label: String, _ view: NSView, trailing: NSView? = nil) {
            let row = NSStackView()
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 10
            let lbl = MVBDialogStyle.makeLabel(label, size: 12, weight: .semibold, secondary: true)
            lbl.widthAnchor.constraint(equalToConstant: 125).isActive = true
            row.addArrangedSubview(lbl)
            row.addArrangedSubview(view)
            if let t = trailing { row.addArrangedSubview(t) }
            root.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        }

        let browseFolderBtn = MVBPillButton(title: "Browse...", variant: .secondary, target: self, action: #selector(browseFolder))
        let browseDiskBtn = MVBPillButton(title: "Browse...", variant: .secondary, target: self, action: #selector(browseDisk))
        let browseISOBtn = MVBPillButton(title: "Browse...", variant: .secondary, target: self, action: #selector(browseISO))

        familyPopup.target = self
        familyPopup.action = #selector(familyChanged)
        versionPopup.target = self
        versionPopup.action = #selector(versionChanged)

        addRow("VM Name", nameField)
        addRow("VM Folder", folderField, trailing: browseFolderBtn)
        addRow("OS Family", familyPopup)
        addRow("OS Version", versionPopup)

        let hwRow = NSStackView()
        hwRow.orientation = .horizontal
        hwRow.alignment = .centerY
        hwRow.spacing = 10
        hwRow.addArrangedSubview(archPopup)
        hwRow.addArrangedSubview(MVBDialogStyle.makeLabel("RAM (MB):", secondary: true))
        hwRow.addArrangedSubview(ramField)
        hwRow.addArrangedSubview(MVBDialogStyle.makeLabel("CPUs:", secondary: true))
        hwRow.addArrangedSubview(cpuField)
        hwRow.addArrangedSubview(MVBDialogStyle.makeLabel("Accel:", secondary: true))
        hwRow.addArrangedSubview(accelPopup)
        addRow("Architecture", hwRow)

        addRow("Firmware", uefiCheck)
        addRow("Virtual Disk", diskModePopup)

        let diskSpecs = NSStackView()
        diskSpecs.orientation = .horizontal
        diskSpecs.alignment = .centerY
        diskSpecs.spacing = 10
        diskSpecs.addArrangedSubview(MVBDialogStyle.makeLabel("Size (GB):", secondary: true))
        diskSpecs.addArrangedSubview(diskSizeField)
        diskSpecs.addArrangedSubview(MVBDialogStyle.makeLabel("Format:", secondary: true))
        diskSpecs.addArrangedSubview(diskFormatPopup)
        diskSpecs.addArrangedSubview(MVBDialogStyle.makeLabel("Bus:", secondary: true))
        diskSpecs.addArrangedSubview(diskBusPopup)
        addRow("New Disk Specs", diskSpecs)

        addRow("Existing Disk", existingDiskField, trailing: browseDiskBtn)
        addRow("Boot ISO", isoField, trailing: browseISOBtn)

        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        root.addArrangedSubview(spacer)

        let btnRow = NSStackView()
        btnRow.orientation = .horizontal
        btnRow.spacing = 10
        let cancelBtn = MVBPillButton(title: "Cancel", variant: .secondary, target: self, action: #selector(cancelTapped))
        let createBtn = MVBPillButton(title: "Create Virtual Machine", variant: .primary, target: self, action: #selector(createTapped))
        btnRow.addArrangedSubview(NSView())
        btnRow.addArrangedSubview(cancelBtn)
        btnRow.addArrangedSubview(createBtn)
        root.addArrangedSubview(btnRow)
        btnRow.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
    }

    @objc private func familyChanged() {
        populateVersions()
        applySelectedPreset()
    }

    @objc private func versionChanged() {
        applySelectedPreset()
    }

    private func populateVersions() {
        let fam = familyPopup.titleOfSelectedItem ?? "Linux"
        let presets = MVBConstants.osPresets[fam] ?? []
        versionPopup.removeAllItems()
        versionPopup.addItems(withTitles: presets.map { $0.version })
    }

    private func applySelectedPreset() {
        let fam = familyPopup.titleOfSelectedItem ?? "Linux"
        let ver = versionPopup.titleOfSelectedItem ?? ""
        guard let preset = MVBConstants.osPresets[fam]?.first(where: { $0.version == ver }) else { return }
        archPopup.selectItem(withTitle: preset.arch)
        ramField.stringValue = "\(preset.ramMB)"
        cpuField.stringValue = "\(preset.cpus)"
        diskSizeField.stringValue = "\(Int(preset.diskGB))"
        diskBusPopup.selectItem(withTitle: preset.bus)
        uefiCheck.state = preset.uefi ? .on : .off
    }

    @objc private func browseFolder() {
        if let p = MVBDialogStyle.browseFile(title: "Choose VM Folder", extensions: [], directoriesOnly: true) {
            folderField.stringValue = p
        }
    }

    @objc private func browseDisk() {
        if let p = MVBDialogStyle.browseFile(title: "Choose Virtual Disk", extensions: ["qcow2", "vdi", "vmdk", "raw", "img"]) {
            existingDiskField.stringValue = p
            diskModePopup.selectItem(at: 1)
        }
    }

    @objc private func browseISO() {
        if let p = MVBDialogStyle.browseFile(title: "Choose Boot ISO Image", extensions: ["iso", "img"]) {
            isoField.stringValue = p
        }
    }

    @objc private func cancelTapped() {
        NSApp.stopModal(withCode: .cancel)
        panel.close()
    }

    @objc private func createTapped() {
        let fam = familyPopup.titleOfSelectedItem ?? "Linux"
        let ver = versionPopup.titleOfSelectedItem ?? ""
        let preset = MVBConstants.osPresets[fam]?.first(where: { $0.version == ver })

        var cfg = VMConfig(
            name: nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
            osFamily: fam,
            osVersion: ver,
            architecture: archPopup.titleOfSelectedItem ?? "aarch64",
            vmFolder: folderField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
            ramMB: Int(ramField.stringValue) ?? 2048,
            cpus: Int(cpuField.stringValue) ?? 2,
            accelerator: accelPopup.titleOfSelectedItem ?? "auto",
            uefiEnabled: uefiCheck.state == .on,
            displayController: preset?.display ?? "virtio-gpu",
            isoPath: isoField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
            networkAdapters: [NetworkAdapter(model: preset?.nic ?? "virtio-net-pci")]
        )
        do {
            try cfg.validated()
        } catch {
            MVBDialogStyle.showAlert(in: panel, title: "Invalid Configuration", message: error.localizedDescription)
            return
        }

        let modeIdx = diskModePopup.indexOfSelectedItem
        let diskMode = modeIdx == 0 ? "create" : (modeIdx == 1 ? "existing" : "none")
        result = Result(
            config: cfg,
            diskMode: diskMode,
            diskSizeGB: Double(diskSizeField.stringValue) ?? 25.0,
            diskFormat: diskFormatPopup.titleOfSelectedItem ?? "qcow2",
            diskBus: diskBusPopup.titleOfSelectedItem ?? "virtio",
            existingDiskPath: existingDiskField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        NSApp.stopModal(withCode: .OK)
        panel.close()
    }

    func runModal() -> Result? {
        let closeGuard = MVBModalCloseGuard(panel: panel)
        defer { _ = closeGuard }
        panel.center()
        let code = NSApp.runModal(for: panel)
        return code == .OK ? result : nil
    }
}

// MARK: - 2. Multi-Tab VM Settings Dialog

final class MVBVMSettingsDialog: NSObject {
    private let panel: NSPanel
    private var vm: VMConfig
    private var savedVM: VMConfig?

    // General
    private let nameField: NSTextField
    private let familyPopup: NSPopUpButton
    private let versionField: NSTextField
    private let descField: NSTextField

    // System
    private let archPopup: NSPopUpButton
    private let ramField: NSTextField
    private let cpuField: NSTextField
    private let accelPopup: NSPopUpButton
    private let chipsetPopup: NSPopUpButton
    private let bootOrderField: NSTextField
    private let uefiCheck: NSButton

    // Display
    private let displayPopup: NSPopUpButton
    private let vramField: NSTextField
    private let vncPortField: NSTextField
    private let hidpiCheck: NSButton

    // Storage
    private let disksListText: NSTextView
    private let isoField: NSTextField

    // Audio / USB / Serial
    private let audioCheck: NSButton
    private let usbCheck: NSButton
    private let serialCheck: NSButton

    // Network
    private let netEnabledCheck: NSButton
    private let netModePopup: NSPopUpButton
    private let netModelPopup: NSPopUpButton
    private let macField: NSTextField
    private let bridgeField: NSTextField
    private let pfText: NSTextView

    // Shared Folders & Extra Args
    private let sharedText: NSTextView
    private let extraArgsField: NSTextField

    init(vm: VMConfig) {
        self.vm = vm
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 700, height: 540),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = "Settings — \(vm.name)"
        MVBDialogStyle.applyAppearance(to: panel)

        nameField = MVBDialogStyle.makeInput(vm.name)
        familyPopup = MVBDialogStyle.makePopup(MVBConstants.osFamilies, selected: vm.osFamily)
        versionField = MVBDialogStyle.makeInput(vm.osVersion)
        descField = MVBDialogStyle.makeInput(vm.description, placeholder: "Optional notes")

        archPopup = MVBDialogStyle.makePopup(MVBConstants.validArchitectures, selected: vm.architecture)
        ramField = MVBDialogStyle.makeInput("\(vm.ramMB)", width: 120)
        cpuField = MVBDialogStyle.makeInput("\(vm.cpus)", width: 100)
        accelPopup = MVBDialogStyle.makePopup(MVBConstants.validAccelerators, selected: vm.accelerator)
        chipsetPopup = MVBDialogStyle.makePopup(["auto", "q35", "pc"], selected: vm.chipset)
        bootOrderField = MVBDialogStyle.makeInput(vm.bootOrder, placeholder: "dc", width: 100)
        uefiCheck = MVBDialogStyle.makeCheckbox("Enable UEFI Firmware", checked: vm.uefiEnabled)

        displayPopup = MVBDialogStyle.makePopup(MVBConstants.validDisplayControllers, selected: vm.displayController)
        vramField = MVBDialogStyle.makeInput("\(vm.vramMB)", width: 100)
        vncPortField = MVBDialogStyle.makeInput("\(vm.vncPort)", width: 100)
        hidpiCheck = MVBDialogStyle.makeCheckbox("Enable HiDPI / Retina Cocoa Scaling", checked: vm.hiDPIRetina)

        disksListText = NSTextView()
        isoField = MVBDialogStyle.makeInput(vm.isoPath, placeholder: "Optional .iso boot image")

        audioCheck = MVBDialogStyle.makeCheckbox("Enable CoreAudio (intel-hda / hda-duplex)", checked: vm.audioEnabled)
        usbCheck = MVBDialogStyle.makeCheckbox("Enable USB 3.0 Controller (qemu-xhci + tablet/kbd)", checked: vm.usbEnabled)
        serialCheck = MVBDialogStyle.makeCheckbox("Enable Serial Console Log (-serial file:...)", checked: vm.serialEnabled)

        let nic = vm.networkAdapters.first ?? NetworkAdapter()
        netEnabledCheck = MVBDialogStyle.makeCheckbox("Enable Network Adapter 1", checked: nic.enabled)
        netModePopup = MVBDialogStyle.makePopup(MVBConstants.validNetworkModes, selected: nic.mode)
        netModelPopup = MVBDialogStyle.makePopup(MVBConstants.validNICModels, selected: nic.model)
        macField = MVBDialogStyle.makeInput(nic.macAddress, width: 180)
        bridgeField = MVBDialogStyle.makeInput(nic.bridgeInterface, placeholder: "en0", width: 120)
        pfText = NSTextView()

        sharedText = NSTextView()
        extraArgsField = MVBDialogStyle.makeInput(vm.extraArgs, placeholder: "e.g. -rtc base=localtime -device virtio-rng-pci")

        super.init()
        buildUI()
        refreshDiskSummary()
        refreshPortForwardsText()
        refreshSharedFoldersText()
    }

    private func buildUI() {
        guard let content = panel.contentView else { return }

        let tabView = NSTabView()
        tabView.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(tabView)

        let btnRow = NSStackView()
        btnRow.orientation = .horizontal
        btnRow.spacing = 10
        btnRow.translatesAutoresizingMaskIntoConstraints = false
        let cancelBtn = MVBPillButton(title: "Cancel", variant: .secondary, target: self, action: #selector(cancelTapped))
        let saveBtn = MVBPillButton(title: "Save Settings", variant: .primary, target: self, action: #selector(saveTapped))
        btnRow.addArrangedSubview(NSView())
        btnRow.addArrangedSubview(cancelBtn)
        btnRow.addArrangedSubview(saveBtn)
        content.addSubview(btnRow)

        NSLayoutConstraint.activate([
            tabView.topAnchor.constraint(equalTo: content.topAnchor, constant: 14),
            tabView.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            tabView.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            tabView.bottomAnchor.constraint(equalTo: btnRow.topAnchor, constant: -14),

            btnRow.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            btnRow.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            btnRow.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -14),
            btnRow.heightAnchor.constraint(equalToConstant: 32)
        ])

        func makeFormTab(_ title: String, rows: [(String, NSView)]) {
            let item = NSTabViewItem(identifier: title)
            item.label = title
            let container = NSView()
            let stack = NSStackView()
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 12
            stack.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 16),
                stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
                stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16)
            ])
            for (lbl, view) in rows {
                let row = NSStackView()
                row.orientation = .horizontal
                row.alignment = .centerY
                row.spacing = 10
                let t = MVBDialogStyle.makeLabel(lbl, size: 12, weight: .semibold, secondary: true)
                t.widthAnchor.constraint(equalToConstant: 130).isActive = true
                row.addArrangedSubview(t)
                row.addArrangedSubview(view)
                stack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            }
            item.view = container
            tabView.addTabViewItem(item)
        }

        // 1. General
        makeFormTab("General", rows: [
            ("VM Name", nameField),
            ("OS Family", familyPopup),
            ("OS Version", versionField),
            ("Description", descField),
            ("Extra QEMU Args", extraArgsField)
        ])

        // 2. System
        makeFormTab("System", rows: [
            ("Architecture", archPopup),
            ("Memory (MB)", ramField),
            ("Processor CPUs", cpuField),
            ("Accelerator", accelPopup),
            ("Chipset", chipsetPopup),
            ("Boot Order", bootOrderField),
            ("Firmware", uefiCheck)
        ])

        // 3. Display & Audio
        makeFormTab("Display & I/O", rows: [
            ("Display Controller", displayPopup),
            ("Video RAM (MB)", vramField),
            ("VNC Port (Headless)", vncPortField),
            ("Retina Scaling", hidpiCheck),
            ("Audio", audioCheck),
            ("USB Controller", usbCheck),
            ("Serial Console", serialCheck)
        ])

        // 4. Storage
        let storageScroll = NSScrollView()
        storageScroll.hasVerticalScroller = true
        storageScroll.borderType = .bezelBorder
        storageScroll.translatesAutoresizingMaskIntoConstraints = false
        storageScroll.heightAnchor.constraint(equalToConstant: 170).isActive = true
        disksListText.isEditable = false
        disksListText.font = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
        disksListText.backgroundColor = MVBTheme.codeBg
        disksListText.textColor = MVBTheme.textPrimary
        storageScroll.documentView = disksListText

        let diskBtns = NSStackView(views: [
            MVBPillButton(title: "+ Attach Disk...", variant: .subtleAccent, target: self, action: #selector(attachDisk)),
            MVBPillButton(title: "Remove Last Disk", variant: .danger, target: self, action: #selector(removeLastDisk))
        ])
        diskBtns.orientation = .horizontal
        diskBtns.spacing = 8

        let isoRow = NSStackView(views: [
            isoField,
            MVBPillButton(title: "Browse ISO...", variant: .secondary, target: self, action: #selector(browseISO)),
            MVBPillButton(title: "Eject", variant: .ghost, target: self, action: #selector(clearISO))
        ])
        isoRow.orientation = .horizontal
        isoRow.spacing = 8

        makeFormTab("Storage", rows: [
            ("Attached Disks", storageScroll),
            ("Disk Actions", diskBtns),
            ("Boot ISO / CD-ROM", isoRow)
        ])

        // 5. Network
        let macRow = NSStackView(views: [
            macField,
            MVBPillButton(title: "Regenerate MAC", variant: .secondary, target: self, action: #selector(regenMAC))
        ])
        macRow.orientation = .horizontal
        macRow.spacing = 8

        let pfScroll = NSScrollView()
        pfScroll.hasVerticalScroller = true
        pfScroll.borderType = .bezelBorder
        pfScroll.translatesAutoresizingMaskIntoConstraints = false
        pfScroll.heightAnchor.constraint(equalToConstant: 100).isActive = true
        pfText.isEditable = true
        pfText.font = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
        pfText.backgroundColor = MVBTheme.inputBg
        pfText.textColor = MVBTheme.textPrimary
        pfScroll.documentView = pfText

        makeFormTab("Network", rows: [
            ("Adapter 1", netEnabledCheck),
            ("Network Mode", netModePopup),
            ("NIC Model", netModelPopup),
            ("MAC Address", macRow),
            ("Bridge Interface", bridgeField),
            ("NAT Port Forwards\n(tcp:2222->22)", pfScroll)
        ])

        // 6. Shared Folders
        let sfScroll = NSScrollView()
        sfScroll.hasVerticalScroller = true
        sfScroll.borderType = .bezelBorder
        sfScroll.translatesAutoresizingMaskIntoConstraints = false
        sfScroll.heightAnchor.constraint(equalToConstant: 200).isActive = true
        sharedText.isEditable = false
        sharedText.font = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
        sharedText.backgroundColor = MVBTheme.codeBg
        sharedText.textColor = MVBTheme.textPrimary
        sfScroll.documentView = sharedText

        let sfBtns = NSStackView(views: [
            MVBPillButton(title: "+ Add Shared Folder...", variant: .subtleAccent, target: self, action: #selector(addSharedFolder)),
            MVBPillButton(title: "Remove Last Folder", variant: .danger, target: self, action: #selector(removeLastSharedFolder))
        ])
        sfBtns.orientation = .horizontal
        sfBtns.spacing = 8

        makeFormTab("Shared Folders", rows: [
            ("9p / virtfs Shares", sfScroll),
            ("Share Actions", sfBtns)
        ])
    }

    private func refreshDiskSummary() {
        if vm.disks.isEmpty {
            disksListText.string = "No virtual hard disks attached."
        } else {
            disksListText.string = vm.disks.enumerated().map { idx, d in
                "[\(idx + 1)] \(d.bus.uppercased()) • \(d.diskFormat) • \(d.path)"
            }.joined(separator: "\n")
        }
    }

    private func refreshPortForwardsText() {
        let rules = vm.networkAdapters.first?.portForwards ?? []
        pfText.string = rules.map { "\($0.protocolType):\($0.hostPort)->\($0.guestPort)" }.joined(separator: "\n")
    }

    private func refreshSharedFoldersText() {
        if vm.sharedFolders.isEmpty {
            sharedText.string = "No shared folders configured. Click '+ Add Shared Folder...' to share a macOS directory via 9p virtfs."
        } else {
            sharedText.string = vm.sharedFolders.map { sf in
                "\(sf.name) → \(sf.hostPath) \(sf.readOnly ? "(Read-Only)" : "(Read/Write)")"
            }.joined(separator: "\n")
        }
    }

    @objc private func attachDisk() {
        if let p = MVBDialogStyle.browseFile(title: "Attach Virtual Disk", extensions: ["qcow2", "vdi", "vmdk", "raw", "img"]) {
            let ext = (p as NSString).pathExtension.lowercased()
            let fmt = MVBConstants.validDiskFormats.contains(ext) ? ext : "qcow2"
            vm.disks.append(StorageAttachment(path: p, mediaType: "disk", bus: "virtio", diskFormat: fmt))
            refreshDiskSummary()
        }
    }

    @objc private func removeLastDisk() {
        if !vm.disks.isEmpty {
            vm.disks.removeLast()
            refreshDiskSummary()
        }
    }

    @objc private func browseISO() {
        if let p = MVBDialogStyle.browseFile(title: "Select Boot ISO", extensions: ["iso", "img"]) {
            isoField.stringValue = p
        }
    }

    @objc private func clearISO() {
        isoField.stringValue = ""
    }

    @objc private func regenMAC() {
        macField.stringValue = MVBConstants.generateMACAddress()
    }

    @objc private func addSharedFolder() {
        if let p = MVBDialogStyle.browseFile(title: "Select Host Folder to Share", extensions: [], directoriesOnly: true) {
            let tag = (p as NSString).lastPathComponent
            vm.sharedFolders.append(SharedFolder(name: tag, hostPath: p))
            refreshSharedFoldersText()
        }
    }

    @objc private func removeLastSharedFolder() {
        if !vm.sharedFolders.isEmpty {
            vm.sharedFolders.removeLast()
            refreshSharedFoldersText()
        }
    }

    @objc private func cancelTapped() {
        NSApp.stopModal(withCode: .cancel)
        panel.close()
    }

    @objc private func saveTapped() {
        vm.name = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        vm.osFamily = familyPopup.titleOfSelectedItem ?? vm.osFamily
        vm.osVersion = versionField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        vm.description = descField.stringValue
        vm.extraArgs = extraArgsField.stringValue

        vm.architecture = archPopup.titleOfSelectedItem ?? vm.architecture
        vm.ramMB = Int(ramField.stringValue) ?? vm.ramMB
        vm.cpus = Int(cpuField.stringValue) ?? vm.cpus
        vm.accelerator = accelPopup.titleOfSelectedItem ?? vm.accelerator
        vm.chipset = chipsetPopup.titleOfSelectedItem ?? vm.chipset
        vm.bootOrder = bootOrderField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        vm.uefiEnabled = uefiCheck.state == .on

        vm.displayController = displayPopup.titleOfSelectedItem ?? vm.displayController
        vm.vramMB = Int(vramField.stringValue) ?? vm.vramMB
        vm.vncPort = Int(vncPortField.stringValue) ?? vm.vncPort
        vm.hiDPIRetina = hidpiCheck.state == .on
        vm.isoPath = isoField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)

        vm.audioEnabled = audioCheck.state == .on
        vm.usbEnabled = usbCheck.state == .on
        vm.serialEnabled = serialCheck.state == .on

        // Parse NAT Port Forwards (format: tcp:2222->22)
        var parsedRules: [PortForwardRule] = []
        for rawLine in pfText.string.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }
            let parts = line.components(separatedBy: "->")
            if parts.count == 2, let gPort = Int(parts[1].trimmingCharacters(in: .whitespaces)) {
                let left = parts[0].components(separatedBy: ":")
                if left.count == 2, let hPort = Int(left[1].trimmingCharacters(in: .whitespaces)) {
                    let proto = left[0].lowercased() == "udp" ? "udp" : "tcp"
                    parsedRules.append(PortForwardRule(name: "Rule \(hPort)", protocolType: proto, hostIP: "127.0.0.1", hostPort: hPort, guestPort: gPort))
                }
            }
        }

        let updatedNIC = NetworkAdapter(
            enabled: netEnabledCheck.state == .on,
            mode: netModePopup.titleOfSelectedItem ?? "NAT",
            model: netModelPopup.titleOfSelectedItem ?? "virtio-net-pci",
            macAddress: macField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
            bridgeInterface: bridgeField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
            portForwards: parsedRules
        )
        vm.networkAdapters = [updatedNIC]

        do {
            try vm.validated()
            savedVM = vm
            NSApp.stopModal(withCode: .OK)
            panel.close()
        } catch {
            MVBDialogStyle.showAlert(in: panel, title: "Validation Error", message: error.localizedDescription)
        }
    }

    func runModal() -> VMConfig? {
        let closeGuard = MVBModalCloseGuard(panel: panel)
        defer { _ = closeGuard }
        panel.center()
        return NSApp.runModal(for: panel) == .OK ? savedVM : nil
    }
}

// MARK: - 3. Virtual Media Manager Dialog

final class MVBMediaManagerDialog: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private let panel: NSPanel
    private let manager: MVBVMManager
    private let tableView = NSTableView()
    private var media: [VirtualDiskRecord] = []

    init(manager: MVBVMManager) {
        self.manager = manager
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 440),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        panel.title = "Virtual Media Manager"
        MVBDialogStyle.applyAppearance(to: panel)
        super.init()
        buildUI()
        reloadData()
    }

    private func buildUI() {
        guard let content = panel.contentView else { return }

        let toolbar = NSStackView(views: [
            MVBPillButton(title: "+ Create Disk", variant: .primary, target: self, action: #selector(createDisk)),
            MVBPillButton(title: "Add Existing...", variant: .secondary, target: self, action: #selector(addExisting)),
            MVBPillButton(title: "Resize", variant: .subtleAccent, target: self, action: #selector(resizeSelected)),
            MVBPillButton(title: "Convert", variant: .secondary, target: self, action: #selector(convertSelected)),
            MVBPillButton(title: "Info", variant: .secondary, target: self, action: #selector(inspectSelected)),
            MVBPillButton(title: "Remove", variant: .danger, target: self, action: #selector(removeSelected)),
            NSView(),
            MVBPillButton(title: "Done", variant: .secondary, target: self, action: #selector(closeTapped))
        ])
        toolbar.orientation = .horizontal
        toolbar.spacing = 8
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(toolbar)

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(scroll)

        for (id, title, w) in [
            ("name", "Media Name", CGFloat(180)),
            ("type", "Type", CGFloat(70)),
            ("format", "Format", CGFloat(70)),
            ("size", "Size", CGFloat(80)),
            ("path", "Path", CGFloat(280))
        ] {
            let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            col.title = title
            col.width = w
            tableView.addTableColumn(col)
        }
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = 26
        scroll.documentView = tableView

        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: content.topAnchor, constant: 14),
            toolbar.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            toolbar.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),

            scroll.topAnchor.constraint(equalTo: toolbar.bottomAnchor, constant: 12),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16)
        ])
    }

    private func reloadData() {
        media = manager.listMedia()
        tableView.reloadData()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { media.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < media.count, let colID = tableColumn?.identifier.rawValue else { return nil }
        let rec = media[row]
        let txt: String
        switch colID {
        case "name": txt = rec.name
        case "type": txt = rec.mediaType.uppercased()
        case "format": txt = rec.diskFormat
        case "size": txt = rec.sizeGB > 0 ? String(format: "%.1f GB", rec.sizeGB) : "ISO"
        default: txt = rec.path
        }
        let lbl = NSTextField(labelWithString: txt)
        lbl.font = NSFont.systemFont(ofSize: 12)
        lbl.textColor = MVBTheme.textPrimary
        lbl.lineBreakMode = .byTruncatingMiddle
        return lbl
    }

    @objc private func createDisk() {
        let alert = NSAlert()
        alert.messageText = "Create New Virtual Hard Disk"
        alert.informativeText = "Enter disk name and size in GB (saved as instant native Apple sparse .img disk)."
        let stack = NSStackView(frame: NSRect(x: 0, y: 0, width: 320, height: 60))
        stack.orientation = .vertical
        stack.spacing = 6
        let nameF = NSTextField(string: "disk_\(Int(Date().timeIntervalSince1970) % 10000)")
        let sizeF = NSTextField(string: "20")
        stack.addArrangedSubview(nameF)
        stack.addArrangedSubview(sizeF)
        alert.accessoryView = stack
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            let folder = manager.storage.getSettings().defaultVMFolder
            do {
                _ = try manager.createVirtualDisk(name: nameF.stringValue, folder: folder, sizeGB: Double(sizeF.stringValue) ?? 20.0, format: "raw")
                reloadData()
            } catch {
                MVBDialogStyle.showAlert(in: panel, title: "Create Disk Failed", message: error.localizedDescription)
            }
        }
    }

    @objc private func addExisting() {
        if let path = MVBDialogStyle.browseFile(title: "Register Disk or ISO", extensions: ["qcow2", "vdi", "vmdk", "raw", "img", "iso"]) {
            _ = manager.addExistingMedia(path: path, mediaType: path.lowercased().hasSuffix(".iso") ? "cdrom" : "disk")
            reloadData()
        }
    }

    @objc private func resizeSelected() {
        let row = tableView.selectedRow
        guard row >= 0, row < media.count else { return }
        let rec = media[row]
        let alert = NSAlert()
        alert.messageText = "Resize \(rec.name)"
        alert.informativeText = "Specify delta or target size (e.g. +10G or 50G)."
        let tf = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        tf.stringValue = "+10G"
        alert.accessoryView = tf
        alert.addButton(withTitle: "Resize")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            do {
                try manager.resizeVirtualDisk(record: rec, sizeSpec: tf.stringValue)
                MVBDialogStyle.showAlert(in: panel, title: "Disk Resized", message: "Successfully resized \(rec.name) by \(tf.stringValue).", style: .informational)
                reloadData()
            } catch {
                MVBDialogStyle.showAlert(in: panel, title: "Resize Failed", message: error.localizedDescription)
            }
        }
    }

    @objc private func inspectSelected() {
        let row = tableView.selectedRow
        guard row >= 0, row < media.count else { return }
        let rec = media[row]
        do {
            let info = try manager.inspectVirtualDisk(record: rec)
            MVBDialogStyle.showAlert(in: panel, title: "Disk Info — \(rec.name)", message: info, style: .informational)
        } catch {
            MVBDialogStyle.showAlert(in: panel, title: "Inspect Failed", message: error.localizedDescription)
        }
    }

    @objc private func convertSelected() {
        let row = tableView.selectedRow
        guard row >= 0, row < media.count else { return }
        let rec = media[row]
        let alert = NSAlert()
        alert.messageText = "Convert \(rec.name)"
        alert.informativeText = "Choose target virtual disk format:"
        let pop = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 180, height: 26), pullsDown: false)
        pop.addItems(withTitles: MVBConstants.validDiskFormats)
        alert.accessoryView = pop
        alert.addButton(withTitle: "Convert")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            let fmt = pop.titleOfSelectedItem ?? "qcow2"
            do {
                let converted = try manager.convertVirtualDisk(record: rec, targetFormat: fmt)
                MVBDialogStyle.showAlert(in: panel, title: "Disk Converted", message: "Saved converted disk: \(converted.name)", style: .informational)
                reloadData()
            } catch {
                MVBDialogStyle.showAlert(in: panel, title: "Conversion Failed", message: error.localizedDescription)
            }
        }
    }

    @objc private func removeSelected() {
        let row = tableView.selectedRow
        guard row >= 0, row < media.count else { return }
        let rec = media[row]
        manager.removeMedia(id: rec.id, deleteFile: false)
        reloadData()
    }

    @objc private func closeTapped() {
        NSApp.stopModal(withCode: .OK)
        panel.close()
    }

    func runModal() {
        let closeGuard = MVBModalCloseGuard(panel: panel)
        defer { _ = closeGuard }
        panel.center()
        _ = NSApp.runModal(for: panel)
    }
}

// MARK: - 4. Clone VM Dialog

final class MVBCloneVMDialog: NSObject {
    struct Result {
        let newName: String
        let linkedClone: Bool
        let regenerateMACs: Bool
    }

    private let panel: NSPanel
    private let nameField: NSTextField
    private let cloneTypePopup: NSPopUpButton
    private let regenMACCheck: NSButton
    private var result: Result?

    init(sourceName: String) {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 230), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = "Clone Virtual Machine"
        MVBDialogStyle.applyAppearance(to: panel)
        nameField = MVBDialogStyle.makeInput("\(sourceName) Clone")
        cloneTypePopup = MVBDialogStyle.makePopup(["Full Clone (Independent Disk Copy)", "Linked Clone (Fast qcow2 Backing File)"], selected: "Full Clone (Independent Disk Copy)")
        regenMACCheck = MVBDialogStyle.makeCheckbox("Generate new MAC addresses for network adapters", checked: true)
        super.init()
        buildUI()
    }

    private func buildUI() {
        guard let content = panel.contentView else { return }
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -18)
        ])

        stack.addArrangedSubview(MVBDialogStyle.makeLabel("New VM Name", weight: .semibold, secondary: true))
        stack.addArrangedSubview(nameField)
        nameField.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        stack.addArrangedSubview(MVBDialogStyle.makeLabel("Clone Type", weight: .semibold, secondary: true))
        stack.addArrangedSubview(cloneTypePopup)
        cloneTypePopup.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        stack.addArrangedSubview(regenMACCheck)

        let btns = NSStackView(views: [
            NSView(),
            MVBPillButton(title: "Cancel", variant: .secondary, target: self, action: #selector(cancelTapped)),
            MVBPillButton(title: "Clone VM", variant: .primary, target: self, action: #selector(okTapped))
        ])
        btns.orientation = .horizontal
        btns.spacing = 10
        stack.addArrangedSubview(btns)
        btns.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    @objc private func cancelTapped() {
        NSApp.stopModal(withCode: .cancel)
        panel.close()
    }

    @objc private func okTapped() {
        let name = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        result = Result(
            newName: name,
            linkedClone: cloneTypePopup.indexOfSelectedItem == 1,
            regenerateMACs: regenMACCheck.state == .on
        )
        NSApp.stopModal(withCode: .OK)
        panel.close()
    }

    func runModal() -> Result? {
        let closeGuard = MVBModalCloseGuard(panel: panel)
        defer { _ = closeGuard }
        panel.center()
        return NSApp.runModal(for: panel) == .OK ? result : nil
    }
}

// MARK: - 5. Take Snapshot Dialog

final class MVBSnapshotDialog: NSObject {
    private let panel: NSPanel
    private let nameField: NSTextField
    private let descField: NSTextField
    private var result: (String, String)?

    override init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 440, height: 210), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = "Take VM Snapshot"
        MVBDialogStyle.applyAppearance(to: panel)
        nameField = MVBDialogStyle.makeInput("Snapshot-\(Int(Date().timeIntervalSince1970) % 10000)")
        descField = MVBDialogStyle.makeInput("", placeholder: "Optional description (e.g. Clean OS install)")
        super.init()
        buildUI()
    }

    private func buildUI() {
        guard let content = panel.contentView else { return }
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -18)
        ])
        stack.addArrangedSubview(MVBDialogStyle.makeLabel("Snapshot Name", weight: .semibold, secondary: true))
        stack.addArrangedSubview(nameField)
        nameField.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        stack.addArrangedSubview(MVBDialogStyle.makeLabel("Description", weight: .semibold, secondary: true))
        stack.addArrangedSubview(descField)
        descField.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        let btns = NSStackView(views: [
            NSView(),
            MVBPillButton(title: "Cancel", variant: .secondary, target: self, action: #selector(cancelTapped)),
            MVBPillButton(title: "Take Snapshot", variant: .primary, target: self, action: #selector(okTapped))
        ])
        btns.orientation = .horizontal
        btns.spacing = 10
        stack.addArrangedSubview(btns)
        btns.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    @objc private func cancelTapped() {
        NSApp.stopModal(withCode: .cancel)
        panel.close()
    }

    @objc private func okTapped() {
        let name = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        result = (name, descField.stringValue)
        NSApp.stopModal(withCode: .OK)
        panel.close()
    }

    func runModal() -> (String, String)? {
        let closeGuard = MVBModalCloseGuard(panel: panel)
        defer { _ = closeGuard }
        panel.center()
        return NSApp.runModal(for: panel) == .OK ? result : nil
    }
}

// MARK: - 6. Live QMP Monitor Console Dialog

final class MVBQMPConsoleDialog: NSObject {
    private let panel: NSPanel
    private let manager: MVBVMManager
    private let vmID: String
    private let outputView = NSTextView()
    private let inputField: NSTextField

    init(manager: MVBVMManager, vm: VMConfig) {
        self.manager = manager
        self.vmID = vm.id
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 640, height: 420), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        panel.title = "QEMU Monitor (QMP) — \(vm.name)"
        MVBDialogStyle.applyAppearance(to: panel)
        inputField = MVBDialogStyle.makeInput("info status", placeholder: "Enter HMP command (e.g. info status, info block, info network)")
        super.init()
        buildUI()
    }

    private func buildUI() {
        guard let content = panel.contentView else { return }
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        outputView.isEditable = false
        outputView.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        outputView.backgroundColor = MVBTheme.codeBg
        outputView.textColor = MVBTheme.textPrimary
        outputView.string = "Connected to QEMU Monitor Protocol (QMP) HMP bridge.\nTry: info status | info block | info network | info cpus\n\n"
        scroll.documentView = outputView
        content.addSubview(scroll)

        let row = NSStackView(views: [
            inputField,
            MVBPillButton(title: "Send", variant: .primary, target: self, action: #selector(sendCommand)),
            MVBPillButton(title: "Close", variant: .secondary, target: self, action: #selector(closeTapped))
        ])
        row.orientation = .horizontal
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(row)

        inputField.target = self
        inputField.action = #selector(sendCommand)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: content.topAnchor, constant: 14),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            scroll.bottomAnchor.constraint(equalTo: row.topAnchor, constant: -12),

            row.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            row.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -14)
        ])
    }

    @objc private func sendCommand() {
        let cmd = inputField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return }
        outputView.string += "(qemu) \(cmd)\n"
        do {
            let out = try manager.runQMPCommand(id: vmID, command: cmd)
            outputView.string += (out.isEmpty ? "(ok)\n" : "\(out)\n")
        } catch {
            outputView.string += "Error: \(error.localizedDescription)\n"
        }
        outputView.scrollToEndOfDocument(nil)
        inputField.stringValue = ""
    }

    @objc private func closeTapped() {
        NSApp.stopModal(withCode: .OK)
        panel.close()
    }

    func runModal() {
        let closeGuard = MVBModalCloseGuard(panel: panel)
        defer { _ = closeGuard }
        panel.center()
        _ = NSApp.runModal(for: panel)
    }
}

// MARK: - 7. Host Preferences Dialog

final class MVBHostPrefsDialog: NSObject {
    private let panel: NSPanel
    private let vmFolderField: NSTextField
    private let qemuArmField: NSTextField
    private let qemuX86Field: NSTextField
    private let qemuImgField: NSTextField
    private let darkModeCheck: NSButton
    private var updated: AppSettings?

    init(settings: AppSettings) {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 600, height: 320), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = "Host Preferences"
        MVBDialogStyle.applyAppearance(to: panel)
        vmFolderField = MVBDialogStyle.makeInput(settings.defaultVMFolder)
        qemuArmField = MVBDialogStyle.makeInput(settings.qemuAarch64Path, placeholder: "Auto-detect (/opt/homebrew/bin/qemu-system-aarch64)")
        qemuX86Field = MVBDialogStyle.makeInput(settings.qemuX86Path, placeholder: "Auto-detect (/opt/homebrew/bin/qemu-system-x86_64)")
        qemuImgField = MVBDialogStyle.makeInput(settings.qemuImgPath, placeholder: "Auto-detect (/opt/homebrew/bin/qemu-img)")
        darkModeCheck = MVBDialogStyle.makeCheckbox("Use High-Contrast Dark Mode", checked: settings.darkMode)
        super.init()
        buildUI()
    }

    private func buildUI() {
        guard let content = panel.contentView else { return }
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -18)
        ])

        func addRow(_ title: String, _ field: NSView, trailing: NSView? = nil) {
            let row = NSStackView()
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 8
            let lbl = MVBDialogStyle.makeLabel(title, weight: .semibold, secondary: true)
            lbl.widthAnchor.constraint(equalToConstant: 150).isActive = true
            row.addArrangedSubview(lbl)
            row.addArrangedSubview(field)
            if let t = trailing { row.addArrangedSubview(t) }
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        addRow("Default VM Folder", vmFolderField, trailing: MVBPillButton(title: "Browse...", variant: .secondary, target: self, action: #selector(browseFolder)))
        addRow("qemu-system-aarch64", qemuArmField)
        addRow("qemu-system-x86_64", qemuX86Field)
        addRow("qemu-img Binary", qemuImgField)
        addRow("Appearance", darkModeCheck)

        let btns = NSStackView(views: [
            NSView(),
            MVBPillButton(title: "Cancel", variant: .secondary, target: self, action: #selector(cancelTapped)),
            MVBPillButton(title: "Save Preferences", variant: .primary, target: self, action: #selector(saveTapped))
        ])
        btns.orientation = .horizontal
        btns.spacing = 10
        stack.addArrangedSubview(btns)
        btns.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    @objc private func browseFolder() {
        if let p = MVBDialogStyle.browseFile(title: "Choose Default VM Folder", extensions: [], directoriesOnly: true) {
            vmFolderField.stringValue = p
        }
    }

    @objc private func cancelTapped() {
        NSApp.stopModal(withCode: .cancel)
        panel.close()
    }

    @objc private func saveTapped() {
        updated = AppSettings(
            darkMode: darkModeCheck.state == .on,
            defaultVMFolder: vmFolderField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
            qemuAarch64Path: qemuArmField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
            qemuX86Path: qemuX86Field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
            qemuImgPath: qemuImgField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        NSApp.stopModal(withCode: .OK)
        panel.close()
    }

    func runModal() -> AppSettings? {
        let closeGuard = MVBModalCloseGuard(panel: panel)
        defer { _ = closeGuard }
        panel.center()
        return NSApp.runModal(for: panel) == .OK ? updated : nil
    }
}

// MARK: - 8. About MacVBox Dialog

enum MVBAboutDialog {
    static func show(in window: NSWindow?) {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.icon = MVBImageIO.loadAppIcon(maxPixelSize: 128)
        alert.messageText = "\(MVBConstants.appName) \(MVBConstants.appVersion)"
        alert.informativeText = """
        Native macOS Virtual Machine Manager built with zero-dependency Apple Swift, AppKit, ImageIO, and QEMU + Apple Hypervisor.framework (HVF).

        • Supports ARM64 (Apple Silicon) & x86_64 virtual machines
        • Live QMP socket control (Pause, Resume, Reset, ACPI Shutdown, HMP Console)
        • Snapshots, Full & Linked Clones, Virtual Media Manager, and Appliance Export/Import
        """
        alert.addButton(withTitle: "OK")
        if let win = window {
            alert.beginSheetModal(for: win, completionHandler: nil)
        } else {
            alert.runModal()
        }
    }
}
