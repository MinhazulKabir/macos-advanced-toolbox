import AppKit
import Foundation

// MARK: - Surface Container View

final class MVBSurfaceView: NSView {
    var fillColorProvider: (() -> NSColor)?
    var borderColorProvider: (() -> NSColor)?
    var cornerRadiusValue: CGFloat = 0
    var borderWidthValue: CGFloat = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        guard let layer = self.layer else { return }
        if let fill = fillColorProvider?() {
            layer.backgroundColor = fill.cgColor
        }
        if let stroke = borderColorProvider?(), borderWidthValue > 0 {
            layer.borderColor = stroke.cgColor
            layer.borderWidth = borderWidthValue
        } else {
            layer.borderWidth = 0
        }
        layer.cornerRadius = cornerRadiusValue
    }

    func refreshTheme() {
        needsDisplay = true
        updateLayer()
    }
}

final class MVBFlippedView: NSView {
    override var isFlipped: Bool { true }
}

// MARK: - High-Contrast Modern Pill Button

enum MVBButtonVariant {
    case primary
    case secondary
    case ghost
    case success
    case warning
    case danger
    case subtleAccent
}

final class MVBPillButton: NSButton {
    var variant: MVBButtonVariant = .secondary {
        didSet { updateAppearance() }
    }
    var cornerRadiusValue: CGFloat = 9 {
        didSet { layer?.cornerRadius = cornerRadiusValue }
    }
    private var isHovered = false
    private var trackingAreaRef: NSTrackingArea?

    override var isEnabled: Bool {
        didSet { updateAppearance() }
    }

    init(title: String, variant: MVBButtonVariant = .secondary, target: AnyObject? = nil, action: Selector? = nil) {
        super.init(frame: .zero)
        self.variant = variant
        self.title = title
        self.target = target
        self.action = action
        self.isBordered = false
        self.wantsLayer = true
        self.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        self.setButtonType(.momentaryChange)
        self.layer?.cornerRadius = cornerRadiusValue
        self.layer?.masksToBounds = true
        updateAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        let f = font ?? NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        let w = (title as NSString).size(withAttributes: [.font: f]).width
        return NSSize(width: max(ceil(w) + 16, 30), height: 30)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        NSCursor.pointingHand.push()
        updateAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        NSCursor.pop()
        updateAppearance()
    }

    func updateAppearance() {
        guard let layer = self.layer else { return }
        layer.cornerRadius = cornerRadiusValue
        alphaValue = isEnabled ? 1.0 : 0.40

        let bg: NSColor
        let fg: NSColor
        let stroke: NSColor?

        switch variant {
        case .primary:
            bg = isHovered ? MVBTheme.accentHover : MVBTheme.accent
            fg = .white
            stroke = nil
        case .secondary:
            bg = isHovered ? MVBTheme.elevatedHover : MVBTheme.elevatedBg
            fg = MVBTheme.textPrimary
            stroke = MVBTheme.borderStrong
        case .ghost:
            bg = isHovered ? MVBTheme.elevatedBg : .clear
            fg = MVBTheme.textPrimary
            stroke = isHovered ? MVBTheme.border : MVBTheme.border.withAlphaComponent(0.5)
        case .success:
            bg = isHovered ? MVBTheme.success : MVBTheme.success.withAlphaComponent(MVBTheme.isDark ? 0.22 : 0.14)
            fg = isHovered ? .white : (MVBTheme.isDark ? MVBTheme.success.blended(withFraction: 0.25, of: .white) ?? MVBTheme.success : MVBTheme.success.blended(withFraction: 0.30, of: .black) ?? MVBTheme.success)
            stroke = MVBTheme.success.withAlphaComponent(0.65)
        case .warning:
            bg = isHovered ? MVBTheme.warning : MVBTheme.warning.withAlphaComponent(MVBTheme.isDark ? 0.22 : 0.15)
            fg = isHovered ? .white : (MVBTheme.isDark ? MVBTheme.warning.blended(withFraction: 0.20, of: .white) ?? MVBTheme.warning : MVBTheme.warning.blended(withFraction: 0.32, of: .black) ?? MVBTheme.warning)
            stroke = MVBTheme.warning.withAlphaComponent(0.65)
        case .danger:
            bg = isHovered ? MVBTheme.danger : MVBTheme.danger.withAlphaComponent(MVBTheme.isDark ? 0.22 : 0.13)
            fg = isHovered ? .white : (MVBTheme.isDark ? MVBTheme.danger.blended(withFraction: 0.20, of: .white) ?? MVBTheme.danger : MVBTheme.danger.blended(withFraction: 0.15, of: .black) ?? MVBTheme.danger)
            stroke = MVBTheme.danger.withAlphaComponent(0.65)
        case .subtleAccent:
            bg = isHovered ? MVBTheme.accent.withAlphaComponent(0.28) : MVBTheme.accent.withAlphaComponent(MVBTheme.isDark ? 0.20 : 0.12)
            fg = MVBTheme.isDark ? MVBTheme.accent.blended(withFraction: 0.30, of: .white) ?? MVBTheme.accent : MVBTheme.accent.blended(withFraction: 0.15, of: .black) ?? MVBTheme.accent
            stroke = MVBTheme.accent.withAlphaComponent(0.55)
        }

        layer.backgroundColor = bg.cgColor
        if let s = stroke {
            layer.borderColor = s.cgColor
            layer.borderWidth = 1.2
        } else {
            layer.borderWidth = 0
        }

        let para = NSMutableParagraphStyle()
        para.alignment = .center
        attributedTitle = NSAttributedString(string: title, attributes: [
            .font: font ?? NSFont.systemFont(ofSize: 12.5, weight: .semibold),
            .foregroundColor: fg,
            .paragraphStyle: para
        ])
    }
}

// MARK: - Proportional Zero-Clipping Segmented Pill

private final class MVBSegmentButton: NSButton {
    var horizontalPadding: CGFloat = 13

    override var intrinsicContentSize: NSSize {
        let f = font ?? NSFont.systemFont(ofSize: 12, weight: .semibold)
        let w = (title as NSString).size(withAttributes: [.font: f]).width
        return NSSize(width: ceil(w) + horizontalPadding * 2, height: 28)
    }
}

final class MVBSegmentedPill: NSView {
    private var buttons: [MVBSegmentButton] = []
    private let stack = NSStackView()
    var selectedIndex: Int = 0 {
        didSet { updateSelectionUI() }
    }
    var onSelect: ((Int) -> Void)?

    init(items: [String], selectedIndex: Int = 0) {
        self.selectedIndex = selectedIndex
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 11
        layer?.borderWidth = 1.2

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .horizontal
        stack.spacing = 4
        stack.distribution = .fill
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4)
        ])

        for (idx, label) in items.enumerated() {
            let btn = MVBSegmentButton(title: label, target: self, action: #selector(handleTap(_:)))
            btn.tag = idx
            btn.isBordered = false
            btn.wantsLayer = true
            btn.layer?.cornerRadius = 8
            btn.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
            btn.setContentHuggingPriority(.required, for: .horizontal)
            btn.setContentCompressionResistancePriority(.required, for: .horizontal)
            buttons.append(btn)
            stack.addArrangedSubview(btn)
        }
        updateSelectionUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        let totalW = buttons.reduce(CGFloat(8)) { acc, b in acc + b.intrinsicContentSize.width } + CGFloat(max(0, buttons.count - 1)) * 4
        return NSSize(width: totalW, height: 36)
    }

    @objc private func handleTap(_ sender: NSButton) {
        selectedIndex = sender.tag
        onSelect?(selectedIndex)
    }

    func updateSelectionUI() {
        layer?.backgroundColor = MVBTheme.trackBg.cgColor
        layer?.borderColor = MVBTheme.borderStrong.cgColor

        for (idx, btn) in buttons.enumerated() {
            let active = idx == selectedIndex
            btn.layer?.backgroundColor = active ? MVBTheme.accent.cgColor : NSColor.clear.cgColor
            btn.layer?.borderWidth = 0

            let para = NSMutableParagraphStyle()
            para.alignment = .center
            btn.attributedTitle = NSAttributedString(string: btn.title, attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: active ? .bold : .semibold),
                .foregroundColor: active ? NSColor.white : MVBTheme.textPrimary,
                .paragraphStyle: para
            ])
        }
    }
}

// MARK: - High-Contrast Tinted Pill Badge

final class MVBBadgeLabel: NSView {
    private let label = NSTextField(labelWithString: "")
    var colorProvider: () -> NSColor {
        didSet { refreshStyle() }
    }

    var text: String {
        get { label.stringValue }
        set {
            label.stringValue = newValue
            invalidateIntrinsicContentSize()
        }
    }

    init(text: String, colorProvider: @escaping () -> NSColor) {
        self.colorProvider = colorProvider
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10

        label.translatesAutoresizingMaskIntoConstraints = false
        label.stringValue = text
        label.font = NSFont.systemFont(ofSize: 11.5, weight: .bold)
        label.alignment = .center
        addSubview(label)

        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 11),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -11)
        ])
        refreshStyle()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func refreshStyle() {
        let base = colorProvider()
        let fg: NSColor
        if MVBTheme.isDark {
            fg = base.blended(withFraction: 0.28, of: .white) ?? base
        } else {
            fg = base.blended(withFraction: 0.30, of: .black) ?? base
        }
        layer?.backgroundColor = base.withAlphaComponent(MVBTheme.isDark ? 0.26 : 0.15).cgColor
        layer?.borderColor = base.withAlphaComponent(MVBTheme.isDark ? 0.65 : 0.55).cgColor
        layer?.borderWidth = 1.2
        label.textColor = fg
    }
}
