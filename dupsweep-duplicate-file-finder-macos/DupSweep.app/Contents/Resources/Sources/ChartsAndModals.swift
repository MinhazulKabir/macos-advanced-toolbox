import Foundation
import AppKit

// MARK: - Drag & Drop Welcome Zone

final class DSDropZoneView: NSView {
    var onFoldersDropped: (([String]) -> Void)?
    private var isDragHighlighted = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let inset = bounds.insetBy(dx: 3, dy: 3)
        let path = NSBezierPath(roundedRect: inset, xRadius: 18, yRadius: 18)

        let bg = isDragHighlighted
            ? NSColor(hex: "#1E96EB").withAlphaComponent(0.08)
            : DSColors.cardBg
        bg.setFill()
        path.fill()

        let stroke = isDragHighlighted ? NSColor(hex: "#1E96EB") : DSColors.dropStroke
        stroke.setStroke()
        path.lineWidth = isDragHighlighted ? 2.5 : 1.5
        let pattern: [CGFloat] = [7, 5]
        path.setLineDash(pattern, count: 2, phase: 0)
        path.stroke()
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        isDragHighlighted = true
        needsDisplay = true
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        isDragHighlighted = false
        needsDisplay = true
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        isDragHighlighted = false
        needsDisplay = true
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [
            .urlReadingFileURLsOnly: true
        ]) as? [URL] else { return false }

        var folders: [String] = []
        let fm = FileManager.default
        for u in urls {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: u.path, isDirectory: &isDir) {
                folders.append(isDir.boolValue ? u.path : u.deletingLastPathComponent().path)
            }
        }
        if !folders.isEmpty {
            onFoldersDropped?(folders)
            return true
        }
        return false
    }
}

// MARK: - CoreGraphics Donut / Pie Chart (Duplicates by Type)

final class DSDonutChartView: NSView {
    var slices: [(category: String, bytes: Int64, count: Int)] = [] {
        didSet { needsDisplay = true }
    }
    var centerText: String = "0 B" {
        didSet { needsDisplay = true }
    }
    var subText: String = "Reclaimable" {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let side = min(bounds.width, bounds.height)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let lineWidth: CGFloat = max(18, side * 0.145)
        let radius = (side - lineWidth) / 2.0 - 6.0

        // Background track ring
        ctx.saveGState()
        ctx.setStrokeColor(DSColors.trackBg.cgColor)
        ctx.setLineWidth(lineWidth)
        ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()

        let total = slices.reduce(Int64(0)) { $0 + $1.bytes }
        if total > 0 {
            var startAngle: CGFloat = .pi / 2.0
            for s in slices where s.bytes > 0 {
                let frac = CGFloat(Double(s.bytes) / Double(total))
                let sweep = frac * .pi * 2.0
                let endAngle = startAngle - sweep
                ctx.saveGState()
                ctx.setStrokeColor(DSConstants.categoryColor(s.category).cgColor)
                ctx.setLineWidth(lineWidth)
                ctx.setLineCap(.butt)
                ctx.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
                ctx.strokePath()
                ctx.restoreGState()
                startAngle = endAngle
            }
        }

        // Center text
        let mainAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 20, weight: .bold),
            .foregroundColor: DSColors.textPrimary
        ]
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: DSColors.textSecondary
        ]
        let mainStr = NSAttributedString(string: centerText, attributes: mainAttrs)
        let subStr = NSAttributedString(string: subText, attributes: subAttrs)
        let mainSz = mainStr.size()
        let subSz = subStr.size()

        mainStr.draw(at: CGPoint(x: center.x - mainSz.width / 2, y: center.y - 2))
        subStr.draw(at: CGPoint(x: center.x - subSz.width / 2, y: center.y - subSz.height - 4))
    }
}

// MARK: - CoreGraphics Horizontal Bar Chart (Duplicates by Category)

final class DSBarChartView: NSView {
    var slices: [(category: String, bytes: Int64, count: Int)] = [] {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let total = max(Int64(1), slices.reduce(Int64(0)) { $0 + $1.bytes })
        let maxBytes = max(Int64(1), slices.map { $0.bytes }.max() ?? 1)

        if slices.isEmpty {
            let empty = NSAttributedString(string: "No duplicate data to chart.", attributes: [
                .font: NSFont.systemFont(ofSize: 13),
                .foregroundColor: DSColors.textSecondary
            ])
            empty.draw(at: CGPoint(x: 16, y: 20))
            return
        }

        let rowH: CGFloat = 34
        let labelW: CGFloat = 105
        let valueW: CGFloat = 145
        let barAreaW = max(80, bounds.width - labelW - valueW - 28)

        for (idx, item) in slices.prefix(8).enumerated() {
            let y = CGFloat(idx) * rowH + 8
            let pct = Int(round(Double(item.bytes) * 100.0 / Double(total)))

            let nameAttr = NSAttributedString(string: item.category, attributes: [
                .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold),
                .foregroundColor: DSColors.textPrimary
            ])
            nameAttr.draw(at: CGPoint(x: 8, y: y + 6))

            // Track
            let trackRect = NSRect(x: labelW, y: y + 8, width: barAreaW, height: 14)
            let trackPath = NSBezierPath(roundedRect: trackRect, xRadius: 7, yRadius: 7)
            DSColors.trackBg.setFill()
            trackPath.fill()

            // Bar fill
            let fillW = max(8, barAreaW * CGFloat(Double(item.bytes) / Double(maxBytes)))
            let fillRect = NSRect(x: labelW, y: y + 8, width: fillW, height: 14)
            let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 7, yRadius: 7)
            DSConstants.categoryColor(item.category).setFill()
            fillPath.fill()

            let valStr = "\(DSConstants.formatSize(item.bytes)) (\(pct)% · \(item.count))"
            let valAttr = NSAttributedString(string: valStr, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium),
                .foregroundColor: DSColors.textSecondary
            ])
            valAttr.draw(at: CGPoint(x: labelW + barAreaW + 12, y: y + 7))
        }
    }
}

// MARK: - Modal: Review and Remove Confirmation Sheet

final class DSReviewRemovePanel: NSPanel {
    private let files: [DuplicateFileItem]
    private let modePopup = NSPopUpButton()
    private let onConfirm: (DSActionMode) -> Void

    init(files: [DuplicateFileItem], defaultMode: String, onConfirm: @escaping (DSActionMode) -> Void) {
        self.files = files
        self.onConfirm = onConfirm
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 460),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        title = "Review and Remove (\(files.count) files)"
        buildContent(defaultMode: defaultMode)
    }

    private func buildContent(defaultMode: String) {
        let root = NSView()
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        contentView = root

        let totalBytes = files.reduce(Int64(0)) { $0 + $1.size }
        let header = NSTextField(labelWithString: "Review \(files.count) selected file(s) · Total: \(DSConstants.formatSize(totalBytes))")
        header.font = .systemFont(ofSize: 15, weight: .bold)
        header.translatesAutoresizingMaskIntoConstraints = false

        let sub = NSTextField(labelWithString: "Verify the files below before applying cleanup. Move to Trash & Move to Folder can be restored anytime from History & Restore.")
        sub.font = .systemFont(ofSize: 12)
        sub.textColor = .secondaryLabelColor
        sub.lineBreakMode = .byWordWrapping
        sub.translatesAutoresizingMaskIntoConstraints = false

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false

        let tv = NSTextView()
        tv.isEditable = false
        tv.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
        let lines = files.prefix(500).map { "• [\($0.category)] \(DSConstants.formatSize($0.size)) — \($0.path)" }
        var bodyText = lines.joined(separator: "\n")
        if files.count > 500 {
            bodyText += "\n… and \(files.count - 500) more files."
        }
        tv.string = bodyText
        scroll.documentView = tv

        let modeLabel = NSTextField(labelWithString: "Removal Action:")
        modeLabel.font = .systemFont(ofSize: 12.5, weight: .semibold)
        modeLabel.translatesAutoresizingMaskIntoConstraints = false

        modePopup.addItems(withTitles: [
            "Move to Trash (Safe)",
            "Replace with Hardlinks",
            "Move to Custom Folder…",
            "Permanent Delete"
        ])
        switch defaultMode {
        case "hardlink": modePopup.selectItem(at: 1)
        case "move": modePopup.selectItem(at: 2)
        case "delete": modePopup.selectItem(at: 3)
        default: modePopup.selectItem(at: 0)
        }
        modePopup.translatesAutoresizingMaskIntoConstraints = false

        let cancelBtn = NSButton(title: "Cancel", target: self, action: #selector(onCancel))
        cancelBtn.bezelStyle = .rounded
        cancelBtn.keyEquivalent = "\u{1b}"
        cancelBtn.translatesAutoresizingMaskIntoConstraints = false

        let confirmBtn = NSButton(title: "Confirm & Remove", target: self, action: #selector(onConfirmClick))
        confirmBtn.bezelStyle = .rounded
        confirmBtn.bezelColor = NSColor(hex: "#F54B4B")
        confirmBtn.keyEquivalent = "\r"
        confirmBtn.translatesAutoresizingMaskIntoConstraints = false

        [header, sub, scroll, modeLabel, modePopup, cancelBtn, confirmBtn].forEach { root.addSubview($0) }

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: root.topAnchor, constant: 18),
            header.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            header.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),

            sub.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 4),
            sub.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            sub.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),

            scroll.topAnchor.constraint(equalTo: sub.bottomAnchor, constant: 12),
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            scroll.bottomAnchor.constraint(equalTo: modePopup.topAnchor, constant: -14),

            modeLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            modeLabel.centerYAnchor.constraint(equalTo: modePopup.centerYAnchor),

            modePopup.leadingAnchor.constraint(equalTo: modeLabel.trailingAnchor, constant: 8),
            modePopup.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -18),
            modePopup.widthAnchor.constraint(equalToConstant: 210),

            confirmBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            confirmBtn.centerYAnchor.constraint(equalTo: modePopup.centerYAnchor),

            cancelBtn.trailingAnchor.constraint(equalTo: confirmBtn.leadingAnchor, constant: -10),
            cancelBtn.centerYAnchor.constraint(equalTo: modePopup.centerYAnchor)
        ])
    }

    @objc private func onCancel() {
        sheetParent?.endSheet(self, returnCode: .cancel)
        close()
    }

    @objc private func onConfirmClick() {
        let mode: DSActionMode
        switch modePopup.indexOfSelectedItem {
        case 1: mode = .hardlink
        case 2: mode = .move
        case 3: mode = .delete
        default: mode = .trash
        }
        sheetParent?.endSheet(self, returnCode: .OK)
        close()
        onConfirm(mode)
    }
}

// MARK: - Modal: Saved Sessions Manager Sheet

final class DSSessionsPanel: NSPanel, NSTableViewDataSource, NSTableViewDelegate {
    private var sessions: [ScanSessionSummary] = []
    private let table = NSTableView()
    private let onLoad: (String) -> Void
    private let onDelete: (String) -> Void

    init(sessions: [ScanSessionSummary], onLoad: @escaping (String) -> Void, onDelete: @escaping (String) -> Void) {
        self.sessions = sessions
        self.onLoad = onLoad
        self.onDelete = onDelete
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 380),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        title = "Saved Scan Sessions"
        buildContent()
    }

    private func buildContent() {
        let root = NSView()
        contentView = root

        let header = NSTextField(labelWithString: "Saved Sessions (\(sessions.count))")
        header.font = .systemFont(ofSize: 15, weight: .bold)
        header.translatesAutoresizingMaskIntoConstraints = false

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false

        let cols: [(String, String, CGFloat)] = [
            ("date", "Date", 130),
            ("roots", "Folders", 260),
            ("groups", "Groups", 70),
            ("wasted", "Reclaimable", 110)
        ]
        for (id, title, w) in cols {
            let c = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            c.title = title
            c.width = w
            table.addTableColumn(c)
        }
        table.dataSource = self
        table.delegate = self
        table.rowHeight = 26
        table.usesAlternatingRowBackgroundColors = true
        scroll.documentView = table

        let delBtn = NSButton(title: "Delete Selected", target: self, action: #selector(onDeleteClick))
        delBtn.bezelStyle = .rounded
        delBtn.translatesAutoresizingMaskIntoConstraints = false

        let closeBtn = NSButton(title: "Close", target: self, action: #selector(onClose))
        closeBtn.bezelStyle = .rounded
        closeBtn.keyEquivalent = "\u{1b}"
        closeBtn.translatesAutoresizingMaskIntoConstraints = false

        let loadBtn = NSButton(title: "Load Session", target: self, action: #selector(onLoadClick))
        loadBtn.bezelStyle = .rounded
        loadBtn.bezelColor = NSColor(hex: "#1E96EB")
        loadBtn.keyEquivalent = "\r"
        loadBtn.translatesAutoresizingMaskIntoConstraints = false

        [header, scroll, delBtn, closeBtn, loadBtn].forEach { root.addSubview($0) }

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            header.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),

            scroll.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 10),
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            scroll.bottomAnchor.constraint(equalTo: loadBtn.topAnchor, constant: -14),

            delBtn.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            delBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),

            loadBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            loadBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),

            closeBtn.trailingAnchor.constraint(equalTo: loadBtn.leadingAnchor, constant: -10),
            closeBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16)
        ])
    }

    func numberOfRows(in tableView: NSTableView) -> Int { sessions.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < sessions.count else { return nil }
        let s = sessions[row]
        let txt: String
        switch tableColumn?.identifier.rawValue {
        case "date": txt = DSConstants.formatDate(s.timestamp)
        case "roots": txt = s.roots.map { ($0 as NSString).abbreviatingWithTildeInPath }.joined(separator: ", ")
        case "groups": txt = "\(s.groupCount)"
        case "wasted": txt = DSConstants.formatSize(s.reclaimableBytes)
        default: txt = ""
        }
        let tf = NSTextField(labelWithString: txt)
        tf.font = .systemFont(ofSize: 12)
        tf.lineBreakMode = .byTruncatingMiddle
        return tf
    }

    @objc private func onLoadClick() {
        let r = table.selectedRow
        guard r >= 0 && r < sessions.count else { return }
        let id = sessions[r].id
        sheetParent?.endSheet(self, returnCode: .OK)
        close()
        onLoad(id)
    }

    @objc private func onDeleteClick() {
        let r = table.selectedRow
        guard r >= 0 && r < sessions.count else { return }
        let id = sessions[r].id
        onDelete(id)
        sessions.remove(at: r)
        table.reloadData()
    }

    @objc private func onClose() {
        sheetParent?.endSheet(self, returnCode: .cancel)
        close()
    }
}

// MARK: - Modal: Line-by-Line Text Diff Viewer Sheet

final class DSTextDiffPanel: NSPanel {
    init(relPath: String, lines: [DSTextDiffLine]) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 500),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        title = "Text Diff — \(relPath)"

        let root = NSView()
        contentView = root

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false

        let tv = NSTextView()
        tv.isEditable = false
        let attr = NSMutableAttributedString()
        let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        for l in lines {
            let fg: NSColor
            let bg: NSColor
            switch l.kind {
            case "add":
                fg = DSColors.congratsFg
                bg = DSColors.congratsBg
            case "del":
                fg = NSColor(hex: "#F54B4B")
                bg = NSColor(hex: "#F54B4B").withAlphaComponent(0.14)
            case "header":
                fg = DSColors.accentBlue
                bg = DSColors.accentBlue.withAlphaComponent(0.12)
            default:
                fg = .labelColor
                bg = .clear
            }
            attr.append(NSAttributedString(string: l.text + "\n", attributes: [
                .font: font,
                .foregroundColor: fg,
                .backgroundColor: bg
            ]))
        }
        tv.textStorage?.setAttributedString(attr)
        scroll.documentView = tv

        let closeBtn = NSButton(title: "Close", target: self, action: #selector(onClose))
        closeBtn.bezelStyle = .rounded
        closeBtn.keyEquivalent = "\u{1b}"
        closeBtn.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(scroll)
        root.addSubview(closeBtn)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            scroll.bottomAnchor.constraint(equalTo: closeBtn.topAnchor, constant: -12),

            closeBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            closeBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -14)
        ])
    }

    @objc private func onClose() {
        sheetParent?.endSheet(self, returnCode: .cancel)
        close()
    }
}

// MARK: - Modal: Side-by-Side Photo Compare Sheet

final class DSPhotoComparePanel: NSPanel {
    private var group: DuplicateGroup
    private let onDone: (DuplicateGroup) -> Void

    init(group: DuplicateGroup, onDone: @escaping (DuplicateGroup) -> Void) {
        self.group = group
        self.onDone = onDone
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 480),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        title = "Side-by-Side Photo Compare (\(group.files.count) photos)"
        buildContent()
    }

    private func buildContent() {
        let root = NSView()
        contentView = root

        let scroll = NSScrollView()
        scroll.hasHorizontalScroller = true
        scroll.hasVerticalScroller = false
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = true
        stack.frame = NSRect(x: 0, y: 0, width: max(740, group.files.count * 256 + 28), height: 390)

        for (idx, file) in group.files.enumerated() {
            let card = NSView()
            card.wantsLayer = true
            card.layer?.backgroundColor = DSColors.cardBg.cgColor
            card.layer?.cornerRadius = 12
            card.layer?.borderWidth = 1
            card.layer?.borderColor = DSColors.border.cgColor
            card.translatesAutoresizingMaskIntoConstraints = false

            let iv = NSImageView()
            iv.imageScaling = .scaleProportionallyUpOrDown
            iv.image = DSImageIO.shared.loadThumbnail(url: URL(fileURLWithPath: file.path), maxPixel: 360)
                ?? NSWorkspace.shared.icon(forFile: file.path)
            iv.translatesAutoresizingMaskIntoConstraints = false

            let nameLbl = NSTextField(labelWithString: file.name)
            nameLbl.font = .systemFont(ofSize: 12.5, weight: .semibold)
            nameLbl.lineBreakMode = .byTruncatingMiddle
            nameLbl.translatesAutoresizingMaskIntoConstraints = false

            let metaLbl = NSTextField(labelWithString: "\(file.dimensions.isEmpty ? "Image" : file.dimensions) · \(DSConstants.formatSize(file.size)) · \(file.similarity)%")
            metaLbl.font = .systemFont(ofSize: 11)
            metaLbl.textColor = .secondaryLabelColor
            metaLbl.translatesAutoresizingMaskIntoConstraints = false

            let chk = NSButton(checkboxWithTitle: "Select for Removal", target: self, action: #selector(onToggle(_:)))
            chk.tag = idx
            chk.state = file.selected ? .on : .off
            chk.translatesAutoresizingMaskIntoConstraints = false

            [iv, nameLbl, metaLbl, chk].forEach { card.addSubview($0) }
            NSLayoutConstraint.activate([
                card.widthAnchor.constraint(equalToConstant: 240),
                card.heightAnchor.constraint(equalToConstant: 360),
                iv.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
                iv.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
                iv.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
                iv.heightAnchor.constraint(equalToConstant: 245),

                nameLbl.topAnchor.constraint(equalTo: iv.bottomAnchor, constant: 8),
                nameLbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
                nameLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),

                metaLbl.topAnchor.constraint(equalTo: nameLbl.bottomAnchor, constant: 4),
                metaLbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
                metaLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),

                chk.topAnchor.constraint(equalTo: metaLbl.bottomAnchor, constant: 10),
                chk.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10)
            ])
            stack.addArrangedSubview(card)
        }

        scroll.documentView = stack

        let doneBtn = NSButton(title: "Done", target: self, action: #selector(onDoneClick))
        doneBtn.bezelStyle = .rounded
        doneBtn.bezelColor = NSColor(hex: "#1E96EB")
        doneBtn.keyEquivalent = "\r"
        doneBtn.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(scroll)
        root.addSubview(doneBtn)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: root.topAnchor, constant: 14),
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 14),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -14),
            scroll.bottomAnchor.constraint(equalTo: doneBtn.topAnchor, constant: -12),

            doneBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            doneBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -14)
        ])
    }

    @objc private func onToggle(_ sender: NSButton) {
        let idx = sender.tag
        guard idx >= 0 && idx < group.files.count else { return }
        group.files[idx].selected = (sender.state == .on)
    }

    @objc private func onDoneClick() {
        sheetParent?.endSheet(self, returnCode: .OK)
        close()
        onDone(group)
    }
}


// MARK: - Interactive Removable Path Chips & Floating Toast

final class DSChipStripView: NSView {
    private let stack = NSStackView()
    var onRemovePath: ((String) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func setPaths(_ paths: [String], alignLeft: Bool = false) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if alignLeft {
            stack.alignment = .leading
        }
        if paths.isEmpty {
            let empty = NSTextField(labelWithString: "No folders selected yet.")
            empty.font = .systemFont(ofSize: 11.5)
            empty.textColor = NSColor(hex: "#8A92A6")
            stack.addArrangedSubview(empty)
            return
        }
        for (idx, p) in paths.prefix(5).enumerated() {
            let short = (p as NSString).lastPathComponent
            let btn = NSButton(title: "📁 \(short)  ×", target: self, action: #selector(onChipClick(_:)))
            btn.bezelStyle = .rounded
            btn.controlSize = .small
            btn.toolTip = "Click to remove \((p as NSString).abbreviatingWithTildeInPath)"
            btn.identifier = NSUserInterfaceItemIdentifier(p)
            btn.tag = idx
            stack.addArrangedSubview(btn)
        }
        if paths.count > 5 {
            let more = NSTextField(labelWithString: "+\(paths.count - 5) more")
            more.font = .systemFont(ofSize: 11, weight: .semibold)
            more.textColor = NSColor(hex: "#1E96EB")
            stack.addArrangedSubview(more)
        }
    }

    @objc private func onChipClick(_ sender: NSButton) {
        if let path = sender.identifier?.rawValue {
            onRemovePath?(path)
        }
    }
}

final class DSToastView: NSView {
    private let label = NSTextField(labelWithString: "")
    private var hideWorkItem: DispatchWorkItem?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 16
        layer?.backgroundColor = NSColor(hex: "#1F2430", alpha: 0.92).cgColor
        alphaValue = 0
        isHidden = true

        label.font = .systemFont(ofSize: 12.5, weight: .semibold)
        label.textColor = .white
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func showMessage(_ text: String) {
        hideWorkItem?.cancel()
        label.stringValue = text
        isHidden = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            animator().alphaValue = 1.0
        }
        let work = DispatchWorkItem { [weak self] in
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.25
                self?.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                self?.isHidden = true
            })
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6, execute: work)
    }
}


// MARK: - Nektony Royal-Blue Gradient Sidebar & Pill Navigation

final class DSGradientSidebarView: NSView {
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let topCol = isDark ? NSColor(hex: "#0E5BD0") : NSColor(hex: "#0A7DF6")
        let botCol = isDark ? NSColor(hex: "#06235E") : NSColor(hex: "#044CAB")
        let grad = NSGradient(starting: topCol, ending: botCol)
        grad?.draw(in: bounds, angle: 90)
    }
}

final class DSBluePillNavButton: NSView {
    let viewId: String
    private let badgeCircle = NSView()
    private let iconImageView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let countBadge = NSTextField(labelWithString: "")
    private var isSelected = false
    private var isHovered = false
    private let isPrimary: Bool
    var onClick: ((String) -> Void)?

    init(viewId: String, symbol: String, title: String, circleHex: String, primary: Bool = true) {
        self.viewId = viewId
        self.isPrimary = primary
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = primary ? 25 : 12

        let circleSize: CGFloat = primary ? 36 : 24
        badgeCircle.wantsLayer = true
        badgeCircle.layer?.cornerRadius = circleSize / 2
        badgeCircle.layer?.backgroundColor = NSColor(hex: circleHex).cgColor
        badgeCircle.translatesAutoresizingMaskIntoConstraints = false

        let cfg = NSImage.SymbolConfiguration(pointSize: primary ? 16.5 : 11.5, weight: primary ? .medium : .semibold)
        if let symImg = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?.withSymbolConfiguration(cfg) {
            iconImageView.image = symImg
            iconImageView.contentTintColor = .white
        }
        iconImageView.imageScaling = .scaleProportionallyDown
        iconImageView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: primary ? 14.5 : 13, weight: primary ? .semibold : .medium)
        titleLabel.textColor = .white
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        countBadge.font = .monospacedDigitSystemFont(ofSize: 10.5, weight: .bold)
        countBadge.textColor = NSColor(hex: "#044CAB")
        countBadge.alignment = .center
        countBadge.wantsLayer = true
        countBadge.layer?.cornerRadius = 8.5
        countBadge.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.94).cgColor
        countBadge.isHidden = true
        countBadge.translatesAutoresizingMaskIntoConstraints = false

        badgeCircle.addSubview(iconImageView)
        [badgeCircle, titleLabel, countBadge].forEach { addSubview($0) }

        let iconBox: CGFloat = primary ? 21 : 14
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: primary ? 50 : 34),

            badgeCircle.leadingAnchor.constraint(equalTo: leadingAnchor, constant: primary ? 8 : 10),
            badgeCircle.centerYAnchor.constraint(equalTo: centerYAnchor),
            badgeCircle.widthAnchor.constraint(equalToConstant: circleSize),
            badgeCircle.heightAnchor.constraint(equalToConstant: circleSize),

            iconImageView.centerXAnchor.constraint(equalTo: badgeCircle.centerXAnchor),
            iconImageView.centerYAnchor.constraint(equalTo: badgeCircle.centerYAnchor),
            iconImageView.widthAnchor.constraint(equalToConstant: iconBox),
            iconImageView.heightAnchor.constraint(equalToConstant: iconBox),

            titleLabel.leadingAnchor.constraint(equalTo: badgeCircle.trailingAnchor, constant: primary ? 12 : 10),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: countBadge.leadingAnchor, constant: -8),

            countBadge.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            countBadge.centerYAnchor.constraint(equalTo: centerYAnchor),
            countBadge.heightAnchor.constraint(equalToConstant: 18),
            countBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 24)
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
            countBadge.stringValue = " \(count) "
            countBadge.isHidden = false
        } else {
            countBadge.isHidden = true
        }
    }

    private func updateStyle() {
        if isSelected {
            layer?.backgroundColor = NSColor.white.withAlphaComponent(0.14).cgColor
            layer?.borderWidth = 1.35
            layer?.borderColor = NSColor.white.withAlphaComponent(0.45).cgColor
            titleLabel.alphaValue = 1.0
        } else if isHovered {
            layer?.backgroundColor = NSColor.white.withAlphaComponent(0.08).cgColor
            layer?.borderWidth = 0
            titleLabel.alphaValue = 1.0
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
            layer?.borderWidth = 0
            titleLabel.alphaValue = isPrimary ? 0.96 : 0.84
        }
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

// MARK: - Big Rounded "+" Drop Card (Merge Folders, Compare Folders, Compare Files)

final class DSBigDropCard: NSView {
    let acceptsFiles: Bool
    var selectedPath: String = "" {
        didSet { updateDisplay() }
    }
    var onPickedPath: ((String) -> Void)?

    private var isDragHover = false
    private let plusBox = NSView()
    private let plusLbl = NSTextField(labelWithString: "+")
    private let fileIcon = NSImageView()
    private let titleLbl = NSTextField(labelWithString: "")
    private let pathLbl = NSTextField(labelWithString: "")

    init(placeholder: String, acceptsFiles: Bool = false) {
        self.acceptsFiles = acceptsFiles
        super.init(frame: .zero)
        wantsLayer = true
        registerForDraggedTypes([.fileURL])

        plusBox.wantsLayer = true
        plusBox.layer?.cornerRadius = 14
        plusBox.layer?.borderWidth = 1.5
        plusBox.layer?.borderColor = NSColor(hex: "#4FA3FF").cgColor
        plusBox.translatesAutoresizingMaskIntoConstraints = false

        plusLbl.font = .systemFont(ofSize: 38, weight: .ultraLight)
        plusLbl.textColor = NSColor(hex: "#1E88F5")
        plusLbl.alignment = .center
        plusLbl.translatesAutoresizingMaskIntoConstraints = false
        plusBox.addSubview(plusLbl)

        fileIcon.imageScaling = .scaleProportionallyUpOrDown
        fileIcon.isHidden = true
        fileIcon.translatesAutoresizingMaskIntoConstraints = false

        titleLbl.stringValue = placeholder
        titleLbl.font = .systemFont(ofSize: 14, weight: .medium)
        titleLbl.textColor = DSColors.textPrimary
        titleLbl.alignment = .center
        titleLbl.lineBreakMode = .byTruncatingMiddle
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        pathLbl.font = .systemFont(ofSize: 11)
        pathLbl.textColor = DSColors.textSecondary
        pathLbl.alignment = .center
        pathLbl.lineBreakMode = .byTruncatingMiddle
        pathLbl.isHidden = true
        pathLbl.translatesAutoresizingMaskIntoConstraints = false

        [plusBox, fileIcon, titleLbl, pathLbl].forEach { addSubview($0) }
        NSLayoutConstraint.activate([
            plusBox.centerXAnchor.constraint(equalTo: centerXAnchor),
            plusBox.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -16),
            plusBox.widthAnchor.constraint(equalToConstant: 70),
            plusBox.heightAnchor.constraint(equalToConstant: 70),

            plusLbl.centerXAnchor.constraint(equalTo: plusBox.centerXAnchor),
            plusLbl.centerYAnchor.constraint(equalTo: plusBox.centerYAnchor, constant: -2),

            fileIcon.centerXAnchor.constraint(equalTo: centerXAnchor),
            fileIcon.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -22),
            fileIcon.widthAnchor.constraint(equalToConstant: 76),
            fileIcon.heightAnchor.constraint(equalToConstant: 76),

            titleLbl.topAnchor.constraint(equalTo: plusBox.bottomAnchor, constant: 16),
            titleLbl.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            titleLbl.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),

            pathLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 4),
            pathLbl.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            pathLbl.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    private func updateDisplay() {
        if selectedPath.isEmpty {
            plusBox.isHidden = false
            fileIcon.isHidden = true
            titleLbl.stringValue = acceptsFiles ? "Choose a file" : "Choose a folder"
            pathLbl.isHidden = true
        } else {
            plusBox.isHidden = true
            fileIcon.isHidden = false
            fileIcon.image = NSWorkspace.shared.icon(forFile: selectedPath)
            titleLbl.stringValue = (selectedPath as NSString).lastPathComponent
            pathLbl.stringValue = (selectedPath as NSString).abbreviatingWithTildeInPath
            pathLbl.isHidden = false
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let inset = bounds.insetBy(dx: 2, dy: 2)
        let path = NSBezierPath(roundedRect: inset, xRadius: 20, yRadius: 20)

        let bg = isDragHover
            ? NSColor(hex: "#1E96EB").withAlphaComponent(0.14)
            : (isDark ? NSColor(hex: "#1E222D") : NSColor(hex: "#F7FBFF"))
        bg.setFill()
        path.fill()

        let stroke = isDragHover
            ? NSColor(hex: "#1E96EB")
            : (isDark ? NSColor(hex: "#2E3A52") : NSColor(hex: "#D4E6FA"))
        stroke.setStroke()
        path.lineWidth = isDragHover ? 2.2 : 1.3
        path.stroke()
    }

    override func mouseUp(with event: NSEvent) {
        let p = NSOpenPanel()
        p.canChooseFiles = acceptsFiles
        p.canChooseDirectories = !acceptsFiles
        p.allowsMultipleSelection = false
        if p.runModal() == .OK, let u = p.url {
            selectedPath = u.path
            onPickedPath?(u.path)
        }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        isDragHover = true; needsDisplay = true
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        isDragHover = false; needsDisplay = true
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        isDragHover = false; needsDisplay = true
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              let first = urls.first else { return false }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: first.path, isDirectory: &isDir) else { return false }
        if acceptsFiles && !isDir.boolValue {
            selectedPath = first.path
            onPickedPath?(first.path)
            return true
        } else if !acceptsFiles && isDir.boolValue {
            selectedPath = first.path
            onPickedPath?(first.path)
            return true
        }
        return false
    }
}

// MARK: - Center Connectors (Merge Funnel & Compare Opposing Arrows)

final class DSMergeConnectorView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let cx = bounds.midX, cy = bounds.midY
        // Left cyan square + Right periwinkle square
        NSColor(hex: "#7CE0F9").setFill()
        NSBezierPath(roundedRect: NSRect(x: cx - 42, y: cy + 6, width: 18, height: 18), xRadius: 4, yRadius: 4).fill()
        NSColor(hex: "#B8C4FA").setFill()
        NSBezierPath(roundedRect: NSRect(x: cx + 24, y: cy + 6, width: 18, height: 18), xRadius: 4, yRadius: 4).fill()

        // Connecting curved bracket
        let line = NSBezierPath()
        line.lineWidth = 4.5
        line.lineCapStyle = .round
        line.lineJoinStyle = .round
        line.move(to: NSPoint(x: cx - 33, y: cy + 4))
        line.line(to: NSPoint(x: cx - 33, y: cy - 6))
        line.line(to: NSPoint(x: cx + 33, y: cy - 6))
        line.line(to: NSPoint(x: cx + 33, y: cy + 4))
        NSColor(hex: "#C5D4EC").setStroke()
        line.stroke()

        // Downward triangle arrow
        let tri = NSBezierPath()
        tri.move(to: NSPoint(x: cx - 12, y: cy - 12))
        tri.line(to: NSPoint(x: cx + 12, y: cy - 12))
        tri.line(to: NSPoint(x: cx, y: cy - 25))
        tri.close()
        NSColor(hex: "#9AC4F8").setFill()
        tri.fill()
    }
}

final class DSCompareArrowsView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let cx = bounds.midX, cy = bounds.midY
        // Top arrow -> (cyan)
        let top = NSBezierPath()
        top.move(to: NSPoint(x: cx - 34, y: cy + 12))
        top.line(to: NSPoint(x: cx - 6, y: cy + 12))
        top.line(to: NSPoint(x: cx - 6, y: cy + 20))
        top.line(to: NSPoint(x: cx + 10, y: cy + 8))
        top.line(to: NSPoint(x: cx - 6, y: cy - 4))
        top.line(to: NSPoint(x: cx - 6, y: cy + 4))
        top.line(to: NSPoint(x: cx - 34, y: cy + 4))
        top.close()
        NSColor(hex: "#7CE0F9").setFill()
        top.fill()

        // Bottom arrow <- (periwinkle)
        let bot = NSBezierPath()
        bot.move(to: NSPoint(x: cx + 34, y: cy - 6))
        bot.line(to: NSPoint(x: cx + 6, y: cy - 6))
        bot.line(to: NSPoint(x: cx + 6, y: cy + 2))
        bot.line(to: NSPoint(x: cx - 10, y: cy - 10))
        bot.line(to: NSPoint(x: cx + 6, y: cy - 22))
        bot.line(to: NSPoint(x: cx + 6, y: cy - 14))
        bot.line(to: NSPoint(x: cx + 34, y: cy - 14))
        bot.close()
        NSColor(hex: "#B8C4FA").setFill()
        bot.fill()
    }
}


// MARK: - Nektony "All duplicates" Components (Circular Search, Split Smart Select, Empty Illustration, Review Pill)

final class DSCircularIconButton: NSView {
    private let imgView = NSImageView()
    private var isHovered = false
    var onClick: (() -> Void)?

    init(symbol: String, tooltip: String) {
        super.init(frame: .zero)
        wantsLayer = true
        toolTip = tooltip

        let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        imgView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip)?.withSymbolConfiguration(cfg)
        imgView.contentTintColor = DSColors.textPrimary
        imgView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imgView)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 36),
            heightAnchor.constraint(equalToConstant: 36),
            imgView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imgView.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        updateStyle()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func updateStyle() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.cornerRadius = 18
            layer?.borderWidth = 1
            layer?.backgroundColor = (isHovered ? DSColors.navHover : DSColors.cardBg).cgColor
            layer?.borderColor = DSColors.border.cgColor
            imgView.contentTintColor = DSColors.textPrimary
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
    override func mouseUp(with event: NSEvent) { onClick?() }
}

final class DSSplitSmartSelectButton: NSView {
    var onSmartSelect: (() -> Void)?
    var onShowMenu: ((NSView) -> Void)?
    private let leftArea = NSView()
    private let rightArea = NSView()
    private var hoverLeft = false
    private var hoverRight = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.backgroundColor = NSColor(hex: "#2580F7").cgColor

        let spark = NSImageView()
        let cfg = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .semibold)
        spark.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Smart Select")?.withSymbolConfiguration(cfg)
        spark.contentTintColor = .white
        spark.translatesAutoresizingMaskIntoConstraints = false

        let lbl = NSTextField(labelWithString: "Smart Select")
        lbl.font = .systemFont(ofSize: 13.5, weight: .semibold)
        lbl.textColor = .white
        lbl.translatesAutoresizingMaskIntoConstraints = false

        let sep = NSView()
        sep.wantsLayer = true
        sep.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.28).cgColor
        sep.translatesAutoresizingMaskIntoConstraints = false

        let chev = NSImageView()
        let cCfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .bold)
        chev.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "Options")?.withSymbolConfiguration(cCfg)
        chev.contentTintColor = .white
        chev.translatesAutoresizingMaskIntoConstraints = false

        leftArea.translatesAutoresizingMaskIntoConstraints = false
        rightArea.translatesAutoresizingMaskIntoConstraints = false
        [leftArea, rightArea, spark, lbl, sep, chev].forEach { addSubview($0) }

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 36),
            widthAnchor.constraint(equalToConstant: 174),

            leftArea.leadingAnchor.constraint(equalTo: leadingAnchor),
            leftArea.topAnchor.constraint(equalTo: topAnchor),
            leftArea.bottomAnchor.constraint(equalTo: bottomAnchor),
            leftArea.trailingAnchor.constraint(equalTo: sep.leadingAnchor),

            rightArea.leadingAnchor.constraint(equalTo: sep.trailingAnchor),
            rightArea.topAnchor.constraint(equalTo: topAnchor),
            rightArea.bottomAnchor.constraint(equalTo: bottomAnchor),
            rightArea.trailingAnchor.constraint(equalTo: trailingAnchor),

            spark.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 15),
            spark.centerYAnchor.constraint(equalTo: centerYAnchor),

            lbl.leadingAnchor.constraint(equalTo: spark.trailingAnchor, constant: 7),
            lbl.centerYAnchor.constraint(equalTo: centerYAnchor),

            sep.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -34),
            sep.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            sep.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            sep.widthAnchor.constraint(equalToConstant: 1),

            chev.centerXAnchor.constraint(equalTo: rightArea.centerXAnchor),
            chev.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if pt.x >= bounds.width - 34 {
            onShowMenu?(self)
        } else {
            onSmartSelect?()
        }
    }
}

final class DSReviewPillButton: NSView {
    private let iconView = NSImageView()
    private let titleLbl = NSTextField(labelWithString: "Review to Remove")
    var isEnabled: Bool = false { didSet { updateStyle() } }
    var onClick: (() -> Void)?

    convenience init(title: String = "Review to Remove", symbol: String = "trash") {
        self.init(frame: .zero)
        titleLbl.stringValue = title
        let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?.withSymbolConfiguration(cfg)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 11

        let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        iconView.image = NSImage(systemSymbolName: "trash", accessibilityDescription: "Remove")?.withSymbolConfiguration(cfg)
        iconView.contentTintColor = .white
        iconView.translatesAutoresizingMaskIntoConstraints = false

        titleLbl.font = .systemFont(ofSize: 14, weight: .semibold)
        titleLbl.textColor = .white
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [iconView, titleLbl])
        stack.orientation = .horizontal
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 40),
            widthAnchor.constraint(equalToConstant: 218),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        updateStyle()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func updateStyle() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            if isEnabled {
                layer?.backgroundColor = NSColor(hex: "#1E88F5").cgColor
                alphaValue = 1.0
            } else {
                layer?.backgroundColor = (isDark ? NSColor(hex: "#3A3F4B") : NSColor(hex: "#CFD5DF")).cgColor
                alphaValue = 0.92
            }
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateStyle()
    }

    override func mouseUp(with event: NSEvent) {
        guard isEnabled else { return }
        onClick?()
    }
}

final class DSDuplicatesEmptyIllustrationView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let cardFill = isDark ? NSColor(hex: "#252936") : NSColor.white
        let cardStroke = isDark ? NSColor(hex: "#3A4052") : NSColor(hex: "#E2E9F5")
        let blueTint = NSColor(hex: "#73AEFF")
        let ringColor = NSColor(hex: "#8BB9FF")

        func drawCard(cx: CGFloat, cy: CGFloat, w: CGFloat, h: CGFloat, angleDeg: CGFloat, symbol: String, symSize: CGFloat) {
            ctx.saveGState()
            ctx.translateBy(x: cx, y: cy)
            ctx.rotate(by: angleDeg * .pi / 180.0)
            let rect = CGRect(x: -w/2, y: -h/2, width: w, height: h)
            let path = NSBezierPath(roundedRect: rect, xRadius: 11, yRadius: 11)
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(isDark ? 0.35 : 0.08)
            shadow.shadowOffset = NSSize(width: 0, height: -3)
            shadow.shadowBlurRadius = 10
            shadow.set()
            cardFill.setFill()
            path.fill()
            NSShadow().set()
            cardStroke.setStroke()
            path.lineWidth = 1
            path.stroke()

            let cfg = NSImage.SymbolConfiguration(pointSize: symSize, weight: .regular)
            if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
                let tinted = NSImage(size: img.size, flipped: false) { r in
                    img.draw(in: r)
                    blueTint.set()
                    r.fill(using: .sourceAtop)
                    return true
                }
                let ir = CGRect(x: -img.size.width/2, y: -img.size.height/2, width: img.size.width, height: img.size.height)
                tinted.draw(in: ir)
            }
            ctx.restoreGState()
        }

        let mx = bounds.midX
        let my = bounds.midY
        // Floating tilted media/document cards matching screenshot
        drawCard(cx: mx - 46, cy: my + 56, w: 62, h: 58, angleDeg: -14, symbol: "film", symSize: 22)
        drawCard(cx: mx + 44, cy: my + 48, w: 56, h: 52, angleDeg: 11, symbol: "camera", symSize: 20)
        drawCard(cx: mx - 58, cy: my - 26, w: 72, h: 66, angleDeg: 16, symbol: "photo", symSize: 26)
        drawCard(cx: mx + 48, cy: my - 22, w: 66, h: 64, angleDeg: -12, symbol: "folder", symSize: 24)
        drawCard(cx: mx - 2, cy: my + 8, w: 74, h: 72, angleDeg: 10, symbol: "doc.on.doc.fill", symSize: 28)

        // Friendly smiling blue magnifying glass in foreground
        let gx = mx + 26
        let gy = my - 42
        let r: CGFloat = 30

        // Handle
        let handle = NSBezierPath()
        handle.lineWidth = 10
        handle.lineCapStyle = .round
        handle.move(to: NSPoint(x: gx + r * 0.72, y: gy - r * 0.72))
        handle.line(to: NSPoint(x: gx + r * 1.48, y: gy - r * 1.48))
        ringColor.setStroke()
        handle.stroke()

        // Glass lens fill + ring
        let lens = NSBezierPath(ovalIn: CGRect(x: gx - r, y: gy - r, width: r * 2, height: r * 2))
        (isDark ? NSColor(hex: "#1E2433") : NSColor(hex: "#F5F9FF")).setFill()
        lens.fill()
        ringColor.setStroke()
        lens.lineWidth = 8
        lens.stroke()

        // Cute eyes & smile inside magnifying glass
        ringColor.setFill()
        NSBezierPath(ovalIn: CGRect(x: gx - 11, y: gy + 2, width: 5, height: 5)).fill()
        NSBezierPath(ovalIn: CGRect(x: gx + 6, y: gy + 2, width: 5, height: 5)).fill()
        let smile = NSBezierPath()
        smile.lineWidth = 2.2
        smile.lineCapStyle = .round
        smile.move(to: NSPoint(x: gx - 8, y: gy - 6))
        smile.curve(to: NSPoint(x: gx + 8, y: gy - 6), controlPoint1: NSPoint(x: gx - 3, y: gy - 12), controlPoint2: NSPoint(x: gx + 3, y: gy - 12))
        ringColor.setStroke()
        smile.stroke()
    }
}
