import AppKit
import Foundation

// MARK: - Modern Pill Button (Flat / Primary / Ghost / Danger with Hover)

enum OllaButtonVariant {
    case primary
    case secondary
    case ghost
    case danger
    case subtleAccent
}

final class OllaPillButton: NSButton {
    var variant: OllaButtonVariant = .secondary {
        didSet { updateAppearance() }
    }
    var cornerRadiusValue: CGFloat = 8 {
        didSet { layer?.cornerRadius = cornerRadiusValue }
    }
    private var isHovered = false
    private var trackingAreaRef: NSTrackingArea?

    override var isEnabled: Bool {
        didSet { updateAppearance() }
    }

    init(title: String, variant: OllaButtonVariant = .secondary, target: AnyObject? = nil, action: Selector? = nil) {
        super.init(frame: .zero)
        self.variant = variant
        self.title = title
        self.target = target
        self.action = action
        self.isBordered = false
        self.wantsLayer = true
        self.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        self.setButtonType(.momentaryChange)
        self.layer?.cornerRadius = cornerRadiusValue
        self.layer?.masksToBounds = true
        updateAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        let base = super.intrinsicContentSize
        return NSSize(width: max(base.width + 22, 32), height: max(base.height + 10, 28))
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
        alphaValue = isEnabled ? 1.0 : 0.45

        let bg: NSColor
        let fg: NSColor
        let stroke: NSColor?

        switch variant {
        case .primary:
            bg = isHovered ? OllaTheme.accentHover : OllaTheme.accent
            fg = NSColor.white
            stroke = nil
        case .secondary:
            bg = isHovered ? OllaTheme.elevatedHover : OllaTheme.elevatedBg
            fg = OllaTheme.textPrimary
            stroke = OllaTheme.border
        case .ghost:
            bg = isHovered ? OllaTheme.elevatedBg : NSColor.clear
            fg = OllaTheme.textPrimary
            stroke = nil
        case .danger:
            bg = isHovered ? OllaTheme.danger : OllaTheme.danger.withAlphaComponent(0.16)
            fg = isHovered ? NSColor.white : OllaTheme.danger
            stroke = OllaTheme.danger.withAlphaComponent(0.45)
        case .subtleAccent:
            bg = isHovered ? OllaTheme.accent.withAlphaComponent(0.24) : OllaTheme.accent.withAlphaComponent(0.14)
            fg = OllaTheme.accent
            stroke = OllaTheme.accent.withAlphaComponent(0.35)
        }

        layer.backgroundColor = bg.cgColor
        if let s = stroke {
            layer.borderColor = s.cgColor
            layer.borderWidth = 1
        } else {
            layer.borderWidth = 0
        }

        let para = NSMutableParagraphStyle()
        para.alignment = .center
        attributedTitle = NSAttributedString(string: title, attributes: [
            .font: font ?? NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: fg,
            .paragraphStyle: para
        ])
    }
}

// MARK: - Modern Segmented Pill Switcher (Proportional or Equal Width, Zero Clipping)

private final class OllaSegmentItemButton: NSButton {
    var horizontalPadding: CGFloat = 14

    override var intrinsicContentSize: NSSize {
        let f = font ?? NSFont.systemFont(ofSize: 12, weight: .semibold)
        let textW = (title as NSString).size(withAttributes: [.font: f]).width
        return NSSize(width: ceil(textW) + horizontalPadding * 2, height: 28)
    }
}

final class OllaSegmentedPill: NSView {
    private var buttons: [OllaSegmentItemButton] = []
    private let stack = NSStackView()
    private let useAccentActiveStyle: Bool
    var selectedIndex: Int = 0 {
        didSet { updateSelectionUI() }
    }
    var onSelect: ((Int) -> Void)?

    init(
        items: [String],
        selectedIndex: Int = 0,
        equalWidth: Bool = true,
        accentActive: Bool = false
    ) {
        self.selectedIndex = selectedIndex
        self.useAccentActiveStyle = accentActive
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.borderWidth = 1

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .horizontal
        stack.spacing = 4
        stack.distribution = equalWidth ? .fillEqually : .fill
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 3),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -3)
        ])

        for (idx, label) in items.enumerated() {
            let btn = OllaSegmentItemButton(title: label, target: self, action: #selector(handleTap(_:)))
            btn.tag = idx
            btn.isBordered = false
            btn.wantsLayer = true
            btn.layer?.cornerRadius = 7
            btn.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
            btn.horizontalPadding = equalWidth ? 10 : 14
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
        let totalW = buttons.reduce(CGFloat(6)) { acc, b in acc + b.intrinsicContentSize.width } + CGFloat(max(0, buttons.count - 1)) * 4
        return NSSize(width: totalW, height: 34)
    }

    @objc private func handleTap(_ sender: NSButton) {
        selectedIndex = sender.tag
        onSelect?(selectedIndex)
    }

    func updateSelectionUI() {
        layer?.backgroundColor = OllaTheme.trackBg.cgColor
        layer?.borderColor = OllaTheme.border.cgColor

        for (idx, btn) in buttons.enumerated() {
            let active = idx == selectedIndex
            if active && useAccentActiveStyle {
                let activeColor = (idx == 0) ? OllaTheme.accent : OllaTheme.accentTeal
                btn.layer?.backgroundColor = activeColor.cgColor
                btn.layer?.borderWidth = 0
                btn.layer?.borderColor = NSColor.clear.cgColor
            } else {
                btn.layer?.backgroundColor = active ? OllaTheme.pillActiveBg.cgColor : NSColor.clear.cgColor
                btn.layer?.borderWidth = active ? 1 : 0
                btn.layer?.borderColor = active ? OllaTheme.borderStrong.cgColor : NSColor.clear.cgColor
            }

            let fg: NSColor
            if active && useAccentActiveStyle {
                fg = NSColor.white
            } else {
                fg = active ? OllaTheme.textPrimary : OllaTheme.textSecondary
            }

            let para = NSMutableParagraphStyle()
            para.alignment = .center
            btn.attributedTitle = NSAttributedString(string: btn.title, attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: active ? .semibold : .medium),
                .foregroundColor: fg,
                .paragraphStyle: para
            ])
        }
    }
}

// MARK: - Soft Tinted Pill Badge

final class OllaBadgeLabel: NSView {
    private let label = NSTextField(labelWithString: "")
    var accentColor: NSColor = OllaTheme.accent {
        didSet { refreshStyle() }
    }

    var text: String {
        get { label.stringValue }
        set {
            label.stringValue = newValue
            invalidateIntrinsicContentSize()
        }
    }

    init(text: String, color: NSColor = OllaTheme.accent) {
        self.accentColor = color
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 9

        label.translatesAutoresizingMaskIntoConstraints = false
        label.stringValue = text
        label.font = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
        label.alignment = .center
        addSubview(label)

        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9)
        ])
        refreshStyle()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func refreshStyle() {
        let fg: NSColor
        if OllaTheme.isDark {
            fg = accentColor.blended(withFraction: 0.22, of: .white) ?? accentColor
        } else {
            fg = accentColor.blended(withFraction: 0.25, of: .black) ?? accentColor
        }
        layer?.backgroundColor = accentColor.withAlphaComponent(OllaTheme.isDark ? 0.24 : 0.14).cgColor
        layer?.borderColor = accentColor.withAlphaComponent(OllaTheme.isDark ? 0.55 : 0.45).cgColor
        layer?.borderWidth = 1
        label.textColor = fg
    }
}

// MARK: - Modern Interactive Starter Card (Welcome Screen)

final class OllaStarterCardView: NSView {
    private let iconBadge = NSView()
    private let iconLabel = NSTextField(labelWithString: "")
    private let titleLabel = NSTextField(labelWithString: "")
    private let descLabel = NSTextField(wrappingLabelWithString: "")
    private let accentColor: NSColor
    private var isHovered = false
    private var trackingAreaRef: NSTrackingArea?
    var onClick: (() -> Void)?

    init(icon: String, title: String, description: String, accent: NSColor) {
        self.accentColor = accent
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 14
        layer?.borderWidth = 1

        iconBadge.translatesAutoresizingMaskIntoConstraints = false
        iconBadge.wantsLayer = true
        iconBadge.layer?.cornerRadius = 10

        iconLabel.translatesAutoresizingMaskIntoConstraints = false
        iconLabel.stringValue = icon
        iconLabel.font = NSFont.systemFont(ofSize: 18)
        iconLabel.alignment = .center
        iconBadge.addSubview(iconLabel)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.stringValue = title
        titleLabel.font = NSFont.systemFont(ofSize: 13.5, weight: .semibold)

        descLabel.translatesAutoresizingMaskIntoConstraints = false
        descLabel.stringValue = description
        descLabel.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
        descLabel.maximumNumberOfLines = 2

        addSubview(iconBadge)
        addSubview(titleLabel)
        addSubview(descLabel)

        NSLayoutConstraint.activate([
            iconBadge.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            iconBadge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            iconBadge.widthAnchor.constraint(equalToConstant: 36),
            iconBadge.heightAnchor.constraint(equalToConstant: 36),

            iconLabel.centerXAnchor.constraint(equalTo: iconBadge.centerXAnchor),
            iconLabel.centerYAnchor.constraint(equalTo: iconBadge.centerYAnchor),

            titleLabel.topAnchor.constraint(equalTo: iconBadge.bottomAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),

            descLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            descLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            descLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            descLabel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -14)
        ])

        refreshTheme()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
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
        refreshTheme()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        NSCursor.pop()
        refreshTheme()
    }

    override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if bounds.contains(pt) {
            onClick?()
        }
    }

    func refreshTheme() {
        layer?.backgroundColor = (isHovered ? OllaTheme.elevatedBg : OllaTheme.cardBg).cgColor
        layer?.borderColor = (isHovered ? accentColor : OllaTheme.borderStrong).cgColor
        iconBadge.layer?.backgroundColor = accentColor.withAlphaComponent(OllaTheme.isDark ? 0.22 : 0.14).cgColor
        titleLabel.textColor = OllaTheme.textPrimary
        descLabel.textColor = OllaTheme.textSecondary
    }
}

// MARK: - Modern Chat & Agent Bubble Card (Top-to-Bottom Flipped Transcript)

final class OllaFlippedView: NSView {
    override var isFlipped: Bool { true }
}

final class OllaAutoHeightTextView: NSTextView {
    private var lastLayoutWidth: CGFloat = 0

    override var intrinsicContentSize: NSSize {
        guard let container = textContainer, let lm = layoutManager else {
            return super.intrinsicContentSize
        }
        lm.ensureLayout(for: container)
        let rect = lm.usedRect(for: container)
        return NSSize(width: NSView.noIntrinsicMetric, height: max(20, ceil(rect.height) + textContainerInset.height * 2 + 4))
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if abs(newSize.width - lastLayoutWidth) > 0.5 {
            lastLayoutWidth = newSize.width
            invalidateIntrinsicContentSize()
        }
    }
}

final class OllaMessageBubbleView: NSView {
    let messageID: String
    private let isUser: Bool
    private let mode: String
    private let cardView = NSView()
    private let headerRow = NSStackView()
    private let avatarBadge = NSView()
    private let avatarLabel = NSTextField(labelWithString: "")
    private let roleLabel = NSTextField(labelWithString: "")
    private let modeBadge: OllaBadgeLabel?
    private let bodyTextView = OllaAutoHeightTextView()

    init(message: OllaMessage, mode: String) {
        self.messageID = message.id
        self.isUser = (message.role == "user")
        self.mode = mode
        self.modeBadge = isUser ? nil : OllaBadgeLabel(
            text: mode == "agent" ? "⚡ Agent" : "💬 Chat",
            color: mode == "agent" ? OllaTheme.accent : OllaTheme.accentTeal
        )
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.wantsLayer = true
        cardView.layer?.cornerRadius = 14
        cardView.layer?.borderWidth = 1
        addSubview(cardView)

        headerRow.translatesAutoresizingMaskIntoConstraints = false
        headerRow.orientation = .horizontal
        headerRow.spacing = 8
        headerRow.alignment = .centerY

        avatarBadge.translatesAutoresizingMaskIntoConstraints = false
        avatarBadge.wantsLayer = true
        avatarBadge.layer?.cornerRadius = 11

        avatarLabel.translatesAutoresizingMaskIntoConstraints = false
        avatarLabel.stringValue = isUser ? "U" : "✦"
        avatarLabel.font = NSFont.systemFont(ofSize: 11, weight: .bold)
        avatarLabel.textColor = .white
        avatarLabel.alignment = .center
        avatarBadge.addSubview(avatarLabel)

        NSLayoutConstraint.activate([
            avatarBadge.widthAnchor.constraint(equalToConstant: 22),
            avatarBadge.heightAnchor.constraint(equalToConstant: 22),
            avatarLabel.centerXAnchor.constraint(equalTo: avatarBadge.centerXAnchor),
            avatarLabel.centerYAnchor.constraint(equalTo: avatarBadge.centerYAnchor)
        ])

        roleLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        roleLabel.stringValue = isUser ? "You" : OllaConstants.appName

        headerRow.addArrangedSubview(avatarBadge)
        headerRow.addArrangedSubview(roleLabel)
        if let badge = modeBadge {
            badge.translatesAutoresizingMaskIntoConstraints = false
            headerRow.addArrangedSubview(badge)
        }

        bodyTextView.translatesAutoresizingMaskIntoConstraints = false
        bodyTextView.isEditable = false
        bodyTextView.isSelectable = true
        bodyTextView.isRichText = true
        bodyTextView.drawsBackground = false
        bodyTextView.isVerticallyResizable = true
        bodyTextView.isHorizontallyResizable = false
        bodyTextView.textContainerInset = NSSize(width: 0, height: 2)
        bodyTextView.textContainer?.lineFragmentPadding = 0
        bodyTextView.textContainer?.widthTracksTextView = true

        cardView.addSubview(headerRow)
        cardView.addSubview(bodyTextView)

        if isUser {
            NSLayoutConstraint.activate([
                cardView.topAnchor.constraint(equalTo: topAnchor),
                cardView.bottomAnchor.constraint(equalTo: bottomAnchor),
                cardView.trailingAnchor.constraint(equalTo: trailingAnchor),
                cardView.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 72),
                cardView.widthAnchor.constraint(greaterThanOrEqualToConstant: 220)
            ])
        } else {
            NSLayoutConstraint.activate([
                cardView.topAnchor.constraint(equalTo: topAnchor),
                cardView.bottomAnchor.constraint(equalTo: bottomAnchor),
                cardView.leadingAnchor.constraint(equalTo: leadingAnchor),
                cardView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24)
            ])
        }

        NSLayoutConstraint.activate([
            headerRow.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 12),
            headerRow.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 14),
            headerRow.trailingAnchor.constraint(lessThanOrEqualTo: cardView.trailingAnchor, constant: -14),

            bodyTextView.topAnchor.constraint(equalTo: headerRow.bottomAnchor, constant: 8),
            bodyTextView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 14),
            bodyTextView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -14),
            bodyTextView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -12)
        ])

        update(message: message)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(message: OllaMessage) {
        if isUser {
            cardView.layer?.backgroundColor = (OllaTheme.isDark
                ? NSColor(calibratedRed: 0.125, green: 0.220, blue: 0.388, alpha: 1.0)
                : NSColor(calibratedRed: 0.878, green: 0.929, blue: 1.0, alpha: 1.0)).cgColor
            cardView.layer?.borderColor = OllaTheme.accent.withAlphaComponent(0.38).cgColor
            avatarBadge.layer?.backgroundColor = OllaTheme.accent.cgColor
        } else {
            cardView.layer?.backgroundColor = OllaTheme.cardBg.cgColor
            cardView.layer?.borderColor = OllaTheme.borderStrong.cgColor
            avatarBadge.layer?.backgroundColor = (mode == "agent" ? OllaTheme.accentPurple : OllaTheme.accentTeal).cgColor
        }
        roleLabel.textColor = OllaTheme.textPrimary
        modeBadge?.refreshStyle()

        let doc = Self.buildAttributedBody(for: message, isUser: isUser)
        bodyTextView.textStorage?.setAttributedString(doc)
        bodyTextView.invalidateIntrinsicContentSize()
    }

    private static func buildAttributedBody(for msg: OllaMessage, isUser: Bool) -> NSAttributedString {
        let doc = NSMutableAttributedString()
        let bodyPara = NSMutableParagraphStyle()
        bodyPara.lineSpacing = 4
        bodyPara.paragraphSpacing = 6

        let codePara = NSMutableParagraphStyle()
        codePara.lineSpacing = 2.5
        codePara.headIndent = 10
        codePara.firstLineHeadIndent = 10

        let bodyFont = NSFont.systemFont(ofSize: 13.5)
        let monoFont = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        let metaFont = NSFont.systemFont(ofSize: 11.5, weight: .semibold)

        if !msg.attachmentNames.isEmpty {
            doc.append(NSAttributedString(string: "📎 \(msg.attachmentNames.joined(separator: ", "))\n\n", attributes: [
                .font: metaFont,
                .foregroundColor: OllaTheme.textSecondary
            ]))
        }

        if !msg.thinking.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            doc.append(NSAttributedString(string: "💭 Reasoning\n", attributes: [
                .font: metaFont,
                .foregroundColor: OllaTheme.warning
            ]))
            doc.append(NSAttributedString(string: msg.thinking + "\n\n", attributes: [
                .font: NSFont.systemFont(ofSize: 12),
                .foregroundColor: OllaTheme.textSecondary,
                .paragraphStyle: bodyPara
            ]))
        }

        for action in msg.toolActions {
            let badge = action.ok ? "✓" : "✕"
            let badgeColor = action.ok ? OllaTheme.success : OllaTheme.danger
            doc.append(NSAttributedString(string: " \(badge) \(action.tool) ", attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .bold),
                .foregroundColor: badgeColor,
                .backgroundColor: badgeColor.withAlphaComponent(0.16)
            ]))
            doc.append(NSAttributedString(string: "  \(action.argumentsSummary)\n", attributes: [
                .font: monoFont,
                .foregroundColor: OllaTheme.textSecondary
            ]))
            let shortOut = action.output.count > 360 ? String(action.output.prefix(360)) + "..." : action.output
            doc.append(NSAttributedString(string: shortOut + "\n\n", attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular),
                .foregroundColor: OllaTheme.textSecondary,
                .backgroundColor: OllaTheme.codeBlockBg,
                .paragraphStyle: codePara
            ]))
        }

        let contentText = msg.content.isEmpty && !isUser ? "Thinking..." : msg.content
        let segments = contentText.components(separatedBy: "```")
        for (idx, seg) in segments.enumerated() {
            if idx % 2 == 1 {
                var codeBody = seg
                if let firstNL = codeBody.firstIndex(of: "\n") {
                    codeBody = String(codeBody[codeBody.index(after: firstNL)...])
                }
                doc.append(NSAttributedString(string: codeBody + "\n", attributes: [
                    .font: monoFont,
                    .foregroundColor: OllaTheme.textPrimary,
                    .backgroundColor: OllaTheme.codeBlockBg,
                    .paragraphStyle: codePara
                ]))
            } else if !seg.isEmpty {
                doc.append(NSAttributedString(string: seg, attributes: [
                    .font: bodyFont,
                    .foregroundColor: OllaTheme.textPrimary,
                    .paragraphStyle: bodyPara
                ]))
            }
        }
        return doc
    }
}
