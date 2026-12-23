import AppKit
import Foundation

// MARK: - Surface & Layout Helpers

final class IMTFlippedView: NSView {
    override var isFlipped: Bool { true }
}

final class IMTSurfaceView: NSView {
    var fillColor: NSColor = .clear { didSet { applyLayerProperties() } }
    var borderColor: NSColor = .clear { didSet { applyLayerProperties() } }
    var cornerRadius: CGFloat = 14 { didSet { applyLayerProperties() } }
    var borderWidth: CGFloat = 1 { didSet { applyLayerProperties() } }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        applyLayerProperties()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        applyLayerProperties()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyLayerProperties()
    }

    private func applyLayerProperties() {
        guard let l = layer else { return }
        l.backgroundColor = fillColor.cgColor
        l.borderColor = borderColor.cgColor
        l.borderWidth = borderWidth
        l.cornerRadius = cornerRadius
        l.masksToBounds = true
    }
}

// MARK: - Sleek Sidebar Navigation Row (Aligned Icon + Smooth Hover)

final class IMTNavRowButton: NSView {
    let index: Int
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    var isSelected = false { didSet { refreshAppearance() } }
    var theme: IMTTheme = IMTTheme(isDark: true) { didSet { refreshAppearance() } }
    var onTap: ((Int) -> Void)?

    init(index: Int, title: String, symbolName: String) {
        self.index = index
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.masksToBounds = true

        let cfg = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: title)?.withSymbolConfiguration(cfg)
        iconView.imageScaling = .scaleProportionallyDown
        iconView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        addSubview(titleLabel)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 33),
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 18),
            iconView.heightAnchor.constraint(equalToConstant: 18),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        refreshAppearance()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let ta = trackingArea { removeTrackingArea(ta) }
        let ta = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(ta)
        trackingArea = ta
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshAppearance()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        NSCursor.pointingHand.push()
        refreshAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        NSCursor.pop()
        refreshAppearance()
    }

    override func mouseDown(with event: NSEvent) {
        onTap?(index)
    }

    func refreshAppearance() {
        let bg: NSColor
        let textFg: NSColor
        let iconFg: NSColor

        if isSelected {
            bg = theme.accentFill
            textFg = .white
            iconFg = .white
            titleLabel.font = .systemFont(ofSize: 12.5, weight: .semibold)
        } else if isHovered {
            bg = theme.isDark ? NSColor.white.withAlphaComponent(0.08) : NSColor.black.withAlphaComponent(0.06)
            textFg = theme.textPrimary
            iconFg = theme.accent
            titleLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        } else {
            bg = .clear
            textFg = theme.textPrimary
            iconFg = theme.accent
            titleLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        }

        layer?.cornerRadius = 9
        layer?.masksToBounds = true
        layer?.backgroundColor = bg.cgColor
        titleLabel.textColor = textFg
        iconView.contentTintColor = iconFg
    }
}

// MARK: - Modern High-Contrast Pill Button with Hover Feedback

final class IMTPillButton: NSButton {
    enum Style { case primary, secondary, success, warning, danger }
    var style: Style = .secondary { didSet { applyStyle() } }
    var theme: IMTTheme = IMTTheme(isDark: true) { didSet { applyStyle() } }
    var minWidth: CGFloat = 56
    private var trackingArea: NSTrackingArea?
    private var isHovered = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        wantsLayer = true
        font = .systemFont(ofSize: 12, weight: .semibold)
        alignment = .center
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    convenience init(title: String, style: Style = .secondary, target: AnyObject?, action: Selector?) {
        self.init(frame: .zero)
        self.title = title
        self.style = style
        self.target = target
        self.action = action
        applyStyle()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize {
        let base = super.intrinsicContentSize
        return NSSize(width: max(base.width + 20, minWidth), height: 30)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let ta = trackingArea { removeTrackingArea(ta) }
        let ta = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(ta)
        trackingArea = ta
    }

    override func mouseEntered(with event: NSEvent) {
        guard isEnabled else { return }
        isHovered = true
        NSCursor.pointingHand.push()
        applyStyle()
    }

    override func mouseExited(with event: NSEvent) {
        if isHovered { NSCursor.pop() }
        isHovered = false
        applyStyle()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyStyle()
    }

    func applyStyle() {
        let fg: NSColor
        var bg: NSColor
        let border: NSColor

        switch style {
        case .primary:
            bg = isHovered ? theme.accentFill.blended(withFraction: 0.14, of: .white) ?? theme.accentFill : theme.accentFill
            fg = .white
            border = .clear
        case .secondary:
            bg = isHovered ? (theme.isDark ? theme.elevatedBg.blended(withFraction: 0.12, of: .white) ?? theme.elevatedBg : theme.elevatedBg.blended(withFraction: 0.06, of: .black) ?? theme.elevatedBg) : theme.elevatedBg
            fg = theme.textPrimary
            border = theme.border
        case .success:
            bg = theme.success.withAlphaComponent(theme.isDark ? (isHovered ? 0.32 : 0.22) : (isHovered ? 0.22 : 0.13))
            fg = theme.success
            border = theme.success.withAlphaComponent(theme.isDark ? 0.52 : 0.42)
        case .warning:
            bg = theme.warning.withAlphaComponent(theme.isDark ? (isHovered ? 0.32 : 0.22) : (isHovered ? 0.22 : 0.13))
            fg = theme.warning
            border = theme.warning.withAlphaComponent(theme.isDark ? 0.52 : 0.42)
        case .danger:
            bg = theme.danger.withAlphaComponent(theme.isDark ? (isHovered ? 0.32 : 0.22) : (isHovered ? 0.22 : 0.13))
            fg = theme.danger
            border = theme.danger.withAlphaComponent(theme.isDark ? 0.52 : 0.42)
        }

        if let l = layer {
            l.cornerRadius = 9
            l.masksToBounds = true
            l.backgroundColor = bg.cgColor
            l.borderColor = border.cgColor
            l.borderWidth = border == .clear ? 0 : 1
        }
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .foregroundColor: isEnabled ? fg : fg.withAlphaComponent(0.45),
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                .paragraphStyle: para
            ]
        )
    }

    override var isEnabled: Bool { didSet { applyStyle() } }
}

// MARK: - Proportional Zero-Clipping Segmented Pill Control

final class IMTSegmentedPill: NSView {
    private var buttons: [NSButton] = []
    private var rawTitles: [String] = []
    private let stack = NSStackView()
    private(set) var selectedIndex: Int = 0
    var onSelect: ((Int) -> Void)?
    var theme: IMTTheme = IMTTheme(isDark: true) { didSet { refreshColors() } }

    init(items: [String]) {
        self.rawTitles = items
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.masksToBounds = true

        stack.orientation = .horizontal
        stack.spacing = 3
        stack.alignment = .centerY
        stack.distribution = .fill
        stack.edgeInsets = NSEdgeInsets(top: 3, left: 4, bottom: 3, right: 4)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: 32)
        ])

        for (idx, title) in items.enumerated() {
            let btn = NSButton(title: title, target: self, action: #selector(handleTap(_:)))
            btn.tag = idx
            btn.isBordered = false
            btn.wantsLayer = true
            btn.layer?.cornerRadius = 7
            btn.font = .systemFont(ofSize: 11.5, weight: .semibold)
            btn.setContentHuggingPriority(.required, for: .horizontal)
            btn.setContentCompressionResistancePriority(.required, for: .horizontal)
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.heightAnchor.constraint(equalToConstant: 24).isActive = true
            buttons.append(btn)
            stack.addArrangedSubview(btn)
        }
        refreshColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshColors()
    }

    func select(index: Int, notify: Bool = false) {
        guard index >= 0 && index < buttons.count else { return }
        selectedIndex = index
        refreshColors()
        if notify { onSelect?(index) }
    }

    @objc private func handleTap(_ sender: NSButton) {
        select(index: sender.tag, notify: true)
    }

    private func refreshColors() {
        if let l = layer {
            l.cornerRadius = 10
            l.masksToBounds = true
            l.backgroundColor = theme.elevatedBg.cgColor
            l.borderColor = theme.border.cgColor
            l.borderWidth = 1
        }

        for (idx, btn) in buttons.enumerated() {
            let active = (idx == selectedIndex)
            btn.layer?.backgroundColor = active ? theme.accentFill.cgColor : NSColor.clear.cgColor
            let textColor: NSColor = active ? .white : theme.textPrimary
            btn.attributedTitle = NSAttributedString(
                string: " \(rawTitles[idx]) ",
                attributes: [
                    .foregroundColor: textColor,
                    .font: NSFont.systemFont(ofSize: 11.5, weight: active ? .bold : .medium)
                ]
            )
        }
    }
}

// MARK: - Badge & Progress Bar

final class IMTBadgeLabel: NSView {
    private let textField = NSTextField(labelWithString: "")
    private var lastFg: NSColor = .labelColor
    private var lastBg: NSColor = .clear

    var stringValue: String {
        get { textField.stringValue }
        set { textField.stringValue = newValue; invalidateIntrinsicContentSize() }
    }

    init(text: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.masksToBounds = true
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)

        textField.stringValue = text
        textField.isEditable = false
        textField.isBordered = false
        textField.drawsBackground = false
        textField.alignment = .center
        textField.font = .systemFont(ofSize: 11, weight: .semibold)
        textField.setContentHuggingPriority(.required, for: .horizontal)
        textField.setContentCompressionResistancePriority(.required, for: .horizontal)
        textField.translatesAutoresizingMaskIntoConstraints = false
        addSubview(textField)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 22),
            textField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            textField.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
            textField.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        layer?.cornerRadius = 8
        layer?.masksToBounds = true
        layer?.backgroundColor = lastBg.cgColor
    }

    func style(fg: NSColor, bg: NSColor) {
        lastFg = fg
        lastBg = bg
        textField.textColor = fg
        layer?.backgroundColor = bg.cgColor
    }
}

final class IMTProgressBar: NSView {
    private let fillView = NSView()
    var progress: Double = 0 { didSet { needsLayout = true } }
    var trackColor: NSColor = .darkGray { didSet { layer?.backgroundColor = trackColor.cgColor } }
    var barColor: NSColor = .systemBlue { didSet { fillView.layer?.backgroundColor = barColor.cgColor } }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 5
        layer?.masksToBounds = true

        fillView.wantsLayer = true
        fillView.layer?.cornerRadius = 5
        addSubview(fillView)

        heightAnchor.constraint(equalToConstant: 10).isActive = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        layer?.cornerRadius = 5
        layer?.masksToBounds = true
        layer?.backgroundColor = trackColor.cgColor
        fillView.layer?.cornerRadius = 5
        fillView.layer?.backgroundColor = barColor.cgColor
    }

    override func layout() {
        super.layout()
        let clamped = CGFloat(max(0.0, min(1.0, progress)))
        fillView.frame = NSRect(x: 0, y: 0, width: bounds.width * clamped, height: bounds.height)
    }
}

// MARK: - Modal Close Guard

final class IMTModalCloseGuard: NSObject, NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        if NSApp.modalWindow != nil {
            NSApp.stopModal(withCode: .cancel)
        }
    }
}
