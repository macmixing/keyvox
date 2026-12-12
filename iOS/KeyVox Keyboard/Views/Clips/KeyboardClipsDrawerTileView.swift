import KeyVoxClips
import UIKit

/// One tile of the keyboard's Clips drawer, drawn as a key: a starred clip, washed in its color
/// with a bar of it along the leading edge, its shape in its color, and one line of its text; or
/// Scratch, in the special keys' plain fill, with its mark, its name, and one line of its text.
/// A tile in the app's Clips drawer also has the clip's star at its trailing edge. A tile whose
/// text is cut off on its one line can grow to show more of it (`isGrown`): its first row stays
/// as it is and, in a taller tile, the text runs on under its first line.
final class KeyboardClipsDrawerTileView: UIControl {
    /// What a tile shows.
    struct Model: Equatable {
        enum Icon: Equatable {
            case clip(ClipLook)
            /// An image from the keyboard's assets.
            case asset(String)
        }

        /// The clip the tile stands for; nil for Scratch.
        let clipID: UUID?
        /// What the tile stands for in the starred order: its clip, or Scratch.
        var orderID: UUID { clipID ?? StarredClipOrder.scratchID }
        let icon: Icon
        var look: ClipLook? {
            guard case let .clip(look) = icon else { return nil }
            return look
        }

        var color: ClipColor? { look?.color }
        /// A name shown in front of the text.
        let name: String?
        let text: String
        /// Whether the clip is starred, for a tile that shows its star; nil for one that does not.
        var isStarred: Bool? = nil

        /// Scratch's tile, under `name`, with Scratch's text.
        static func scratch(name: String, text: String) -> Self {
            Model(clipID: nil, icon: .asset("keyvox-scratch-mark"), name: name, text: text)
        }
    }

    private enum Metrics {
        static let horizontalPadding: CGFloat = 14
        static let barWidth: CGFloat = 3
        /// How strongly the clip's color is laid over the key fill.
        static let colorWashOpacity: CGFloat = 0.16
        /// The side of the square an asset image is drawn in, inside the icon's own square.
        static let assetIconSide: CGFloat = 20
        static let starredColor = UIColor.systemYellow
    }

    /// How strongly a tile shows while another one is lifted to move.
    static let restingOpacity: CGFloat = 0.4

    private(set) var model: Model
    /// Called when the star is tapped.
    var onToggleStar: (() -> Void)?
    /// What the tile is drawn on when that is not the keyboard's own backdrop, as in the app; nil
    /// in the keyboard, where the tile tints the backdrop the system draws behind it.
    var backdropColor: UIColor? {
        didSet {
            guard backdropColor != oldValue else { return }
            updateVisualState()
        }
    }
    /// The typeface of the tile's line of text.
    private let textFont: (CGFloat) -> UIFont

    /// How much the tile's contents shrink from their usual size, below 1 under Display Zoom.
    var sizeScale: CGFloat = 1 {
        didSet {
            guard sizeScale != oldValue else { return }
            updateContents()
            setNeedsLayout()
        }
    }

    /// How much larger the tile is drawn while it is lifted.
    var liftScale = ClipRowLook.liftScale
    /// Whether the tile is held up over the list while it is dragged to a new place.
    var isLifted = false {
        didSet {
            guard isLifted != oldValue else { return }
            updateVisualState()
        }
    }

    /// Whether the tile shows its held-down look with no finger's touch on it: for a tap that has
    /// just landed on it, or while a long press that took its touch lifts it.
    var showsPress = false {
        didSet {
            guard showsPress != oldValue else { return }
            updateVisualState()
        }
    }

    /// How tall the tile is at rest, one row; a grown tile keeps its first row's contents there.
    var rowHeight: CGFloat = KeyboardStyle.keyHeight {
        didSet {
            guard rowHeight != oldValue else { return }
            setNeedsLayout()
        }
    }

    /// Whether the tile has grown to show more of its text than its one line holds. Set inside an
    /// animation that eases in and out, with the tile's new size, it changes smoothly.
    var isGrown = false {
        didSet {
            guard isGrown != oldValue else { return }
            updateVisualState()
            setNeedsLayout()
        }
    }

    /// Whether the tile has grown over its neighbors. Its backing eases in as it grows, with a held
    /// tile's darker look, and fades as it shrinks back to its resting look.
    var isOverNeighbors = false {
        didSet {
            guard isOverNeighbors != oldValue else { return }
            updateVisualState()
        }
    }

    /// Whether the text is cut off on its one line, so a larger tile would show more of it.
    var isTextCutOff: Bool { textNeedsMoreThanOneLine(widerBy: 0) }

    /// Whether the text needs more than one line in a tile `extra` points wider than this one.
    func textNeedsMoreThanOneLine(widerBy extra: CGFloat) -> Bool {
        layoutIfNeeded()
        let width = textLabel.bounds.width + extra
        guard textLabel.bounds.width > 0, let font = textLabel.font else { return false }
        let text = model.text as NSString
        // A beginning of the text that needs more than one line means all of it does, so only as
        // much is measured as it takes to tell: a character per point of width to start, more than
        // one line holds of ordinary text, doubled until it needs more than one line or is all of it.
        var length = Int(width.rounded(.up))
        while true {
            let end = length < text.length
                ? text.rangeOfComposedCharacterSequence(at: length - 1).upperBound
                : text.length
            let height = (text.substring(to: end) as NSString).boundingRect(
                with: CGSize(width: width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: [.font: font],
                context: nil
            ).height
            // More than one line of it.
            if height > font.lineHeight * 1.5 { return true }
            if end == text.length { return false }
            length = end * 2
        }
    }

    /// Whether the tile stands back while another one is lifted.
    var isResting = false {
        didSet {
            guard isResting != oldValue else { return }
            alpha = isResting ? Self.restingOpacity : 1
        }
    }

    private let backgroundView = UIView()
    private let liftBackingView = UIView()
    private let fillView = UIView()
    private let colorWashView = UIView()
    private let barView = UIView()
    /// Holds the icon and the words, and ends them at the tile's edge while it changes size.
    private let contentView = UIView()
    private let iconView = UIImageView()
    private let nameLabel = UILabel()
    private let textLabel = UILabel()
    /// The text on as many lines as a grown tile has room for, in the one-line text's place.
    private let fullTextLabel = UILabel()
    private let starButton = UIButton(type: .custom)
    private lazy var borderRenderer = KeyboardRoundedBorderRenderer(containerView: backgroundView)

    init(model: Model, textFont: @escaping (CGFloat) -> UIFont) {
        self.model = model
        self.textFont = textFont
        super.init(frame: .zero)
        configureView()
        updateContents()
        updateVisualState()
        registerForTraitChanges([UITraitUserInterfaceStyle.self, KeyboardThemeTrait.self]) { (self: Self, _: UITraitCollection) in
            self.drawAssetIcon()
            self.updateVisualState()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue else { return }
            updateVisualState()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        backgroundView.frame = bounds
        liftBackingView.frame = bounds
        fillView.frame = bounds
        colorWashView.frame = bounds
        contentView.frame = bounds
        barView.frame = CGRect(
            x: effectiveUserInterfaceLayoutDirection == .rightToLeft ? bounds.width - Metrics.barWidth : 0,
            y: 0,
            width: Metrics.barWidth,
            height: bounds.height
        )
        // The border and the shadow are paths, which a view's animation does not carry along; in
        // one, as when the tile grows or shrinks, they ease with it.
        let easing = UIView.inheritedAnimationDuration > 0 ? UIView.inheritedAnimationDuration : nil
        borderRenderer.updatePath(
            cornerRadius: KeyboardStyle.keyCornerRadius,
            borderWidth: KeyboardStyle.keyBorderWidth,
            easingOver: easing
        )
        let shadowLayer = backgroundView.layer
        let shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: KeyboardStyle.keyCornerRadius).cgPath
        if let easing, let current = shadowLayer.presentation()?.shadowPath ?? shadowLayer.shadowPath {
            let ease = CABasicAnimation(keyPath: "shadowPath")
            ease.fromValue = current
            ease.toValue = shadowPath
            ease.duration = easing
            ease.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            shadowLayer.add(ease, forKey: "shadowPath")
        }
        shadowLayer.shadowPath = shadowPath

        // The icon, the name when there is one, then the text, in a row from the leading edge:
        // the tile's one row, and the first row of a grown tile.
        let rowHeight = isGrown ? min(rowHeight, bounds.height) : bounds.height
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let spacing = ClipRowLook.iconTextSpacing * sizeScale
        let starWidth = starButton.isHidden ? 0 : ClipRowLook.starSide * sizeScale
        let starX = isRightToLeft ? 0 : bounds.width - starWidth
        starButton.frame = CGRect(x: starX, y: 0, width: starWidth, height: rowHeight)
        let padding = Metrics.horizontalPadding * sizeScale
        let content = CGRect(
            x: padding,
            y: 0,
            width: max(bounds.width - 2 * padding - (starWidth > 0 ? starWidth - padding : 0), 0),
            height: bounds.height
        )
        var leading = content.minX
        func place(_ view: UIView, width: CGFloat, height: CGFloat) {
            let x = isRightToLeft ? bounds.width - leading - width : leading
            view.frame = CGRect(x: x, y: rowHeight / 2 - height / 2, width: width, height: height).integral
            leading += width + spacing
        }
        let iconSide = ClipRowLook.iconSide * sizeScale
        place(iconView, width: iconSide, height: iconSide)
        let nameLeading = leading
        if nameLabel.isHidden == false {
            let nameSize = nameLabel.sizeThatFits(content.size)
            place(nameLabel, width: min(nameSize.width, max(content.maxX - leading, 0)), height: nameSize.height)
        }
        let textLeading = leading
        place(textLabel, width: max(content.maxX - leading, 0), height: textLabel.sizeThatFits(content.size).height)

        guard isGrown else { return }
        // The whole text starts where the one line is and runs on under it, with as much room
        // under its last line as there is over its first. It is put there at once, and the
        // growing tile shows more of it.
        let line = textLabel.frame
        let room = bounds.height - 2 * line.minY
        fullTextLabel.numberOfLines = max(Int(room / fullTextLabel.font.lineHeight), 1)
        var textFrame = line
        if nameLabel.isHidden == false {
            // Scratch's text starts after its name, as the one line does, and runs on under the
            // name from its leading edge.
            textFrame.size.width = max(content.maxX - nameLeading, 0)
            textFrame.origin.x = isRightToLeft ? bounds.width - nameLeading - textFrame.width : nameLeading
            setScratchText(firstLineIndent: textLeading - nameLeading, isRightToLeft: isRightToLeft)
        }
        let height = min(fullTextLabel.sizeThatFits(CGSize(width: textFrame.width, height: room)).height, room)
        textFrame.size.height = height.rounded(.up)
        UIView.performWithoutAnimation {
            fullTextLabel.frame = textFrame
        }
    }

    /// Sets Scratch's whole text with its first line set in by `firstLineIndent` from the
    /// leading edge, past its name.
    private func setScratchText(firstLineIndent: CGFloat, isRightToLeft: Bool) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.firstLineHeadIndent = firstLineIndent
        paragraph.baseWritingDirection = isRightToLeft ? .rightToLeft : .leftToRight
        paragraph.lineBreakMode = .byTruncatingTail
        let font: UIFont = textLabel.font
        let color: UIColor = textLabel.textColor
        fullTextLabel.attributedText = NSAttributedString(
            string: model.text,
            attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
        )
    }

    private func configureView() {
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = [model.name, model.text].compactMap { $0 }.filter { $0.isEmpty == false }.joined(separator: ", ")

        backgroundView.isUserInteractionEnabled = false
        liftBackingView.isUserInteractionEnabled = false
        liftBackingView.layer.cornerRadius = KeyboardStyle.keyCornerRadius
        fillView.isUserInteractionEnabled = false
        fillView.layer.cornerRadius = KeyboardStyle.keyCornerRadius
        fillView.clipsToBounds = true
        colorWashView.isHidden = model.color == nil
        barView.isHidden = model.color == nil
        contentView.isUserInteractionEnabled = false
        contentView.clipsToBounds = true
        contentView.layer.cornerRadius = KeyboardStyle.keyCornerRadius
        nameLabel.isHidden = model.name == nil
        nameLabel.text = model.name
        nameLabel.textColor = KeyboardStyle.keyLabelColor
        textLabel.text = model.text
        textLabel.lineBreakMode = .byTruncatingTail
        // Scratch's text reads as the page's contents beside its name; a clip's text is the tile.
        textLabel.textColor = model.name == nil ? KeyboardStyle.keyLabelColor : KeyboardStyle.secondaryLabelColor
        fullTextLabel.text = model.text
        fullTextLabel.lineBreakMode = .byTruncatingTail
        fullTextLabel.textColor = textLabel.textColor
        starButton.isHidden = model.isStarred == nil
        starButton.isAccessibilityElement = false
        starButton.addTarget(self, action: #selector(handleStarTap), for: .touchUpInside)

        addSubview(backgroundView)
        backgroundView.addSubview(liftBackingView)
        backgroundView.addSubview(fillView)
        fillView.addSubview(colorWashView)
        fillView.addSubview(barView)
        addSubview(contentView)
        contentView.addSubview(iconView)
        contentView.addSubview(nameLabel)
        contentView.addSubview(textLabel)
        contentView.addSubview(fullTextLabel)
        addSubview(starButton)
        _ = borderRenderer
    }

    /// Shows the clip starred or not, as when it moves between the starred and unstarred clips.
    func setStarred(_ isStarred: Bool?) {
        guard isStarred != model.isStarred else { return }
        model.isStarred = isStarred
        starButton.isHidden = isStarred == nil
        updateContents()
        updateVisualState()
        setNeedsLayout()
    }

    @objc
    private func handleStarTap() {
        onToggleStar?()
    }

    /// Draws the icon and sets the typefaces at the tile's size.
    private func updateContents() {
        switch model.icon {
        case let .clip(look):
            iconView.contentMode = .center
            iconView.image = UIImage(
                systemName: look.shape.symbolName,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: ClipRowLook.symbolSize * sizeScale)
            )
        case .asset:
            drawAssetIcon()
        }
        if let isStarred = model.isStarred {
            starButton.setImage(
                UIImage(
                    systemName: isStarred ? "star.fill" : "star",
                    withConfiguration: UIImage.SymbolConfiguration(pointSize: ClipRowLook.starSize * sizeScale)
                ),
                for: .normal
            )
        }
        nameLabel.font = KeyboardTypography.font(ClipRowLook.textSize * sizeScale, variant: .medium)
        textLabel.font = textFont(ClipRowLook.textSize * sizeScale)
        fullTextLabel.font = textLabel.font
    }

    /// Draws an asset icon as a finished image at its size and in its color, as the toolbar's
    /// marks are drawn, so the keyboard never tints a vector image live.
    private func drawAssetIcon() {
        guard case let .asset(name) = model.icon, let image = UIImage(named: name) else { return }
        let side = Metrics.assetIconSide * sizeScale
        let size = CGSize(width: side, height: side)
        let color = (model.color?.systemColor ?? KeyboardStyle.keyLabelColor).resolvedColor(with: traitCollection)
        let format = UIGraphicsImageRendererFormat(for: traitCollection)
        format.opaque = false
        iconView.contentMode = .center
        iconView.image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let rect = CGRect(origin: .zero, size: size)
            image.withRenderingMode(.alwaysOriginal).draw(in: rect)
            color.setFill()
            UIRectFillUsingBlendMode(rect, .sourceIn)
        }.withRenderingMode(.alwaysOriginal)
    }

    private func updateVisualState() {
        let fill: UIColor
        if isHighlighted || showsPress {
            fill = model.color == nil ? KeyboardStyle.specialKeyPressedFillColor : KeyboardStyle.keyPressedFillColor
        } else {
            fill = model.color == nil ? KeyboardStyle.specialKeyFillColor : KeyboardStyle.keyFillColor
        }
        fillView.backgroundColor = KeyboardStyle.keyTintColor(fill)
        // A key's fill lets the keyboard's backdrop show through it; a lifted or grown tile is
        // drawn on a stand-in for the backdrop, so the tiles under it do not show through it.
        let isOverOtherTiles = isLifted || isOverNeighbors
        liftBackingView.backgroundColor = backdropColor
            ?? (isOverOtherTiles ? KeyboardStyle.keyBackdropStandInColor : .clear)
        textLabel.alpha = isGrown ? 0 : 1
        fullTextLabel.alpha = isGrown ? 1 : 0
        let clipColor = model.color?.systemColor
        colorWashView.backgroundColor = clipColor?.withAlphaComponent(Metrics.colorWashOpacity)
        barView.backgroundColor = clipColor
        iconView.tintColor = clipColor ?? KeyboardStyle.keyLabelColor
        starButton.tintColor = model.isStarred == true ? Metrics.starredColor : KeyboardStyle.secondaryLabelColor
        borderRenderer.strokeColor = KeyboardStyle.keyBorderColor.resolvedColor(with: traitCollection).cgColor

        transform = isLifted ? CGAffineTransform(scaleX: liftScale, y: liftScale) : .identity
        let layer = backgroundView.layer
        layer.shadowColor = UIColor.black.cgColor
        if isOverOtherTiles {
            layer.shadowOpacity = Float(ClipRowLook.liftShadowOpacity)
            layer.shadowRadius = ClipRowLook.liftShadowRadius
            layer.shadowOffset = CGSize(width: 0, height: ClipRowLook.liftShadowDrop)
        } else {
            let shadow = KeyboardStyle.keyShadow
            layer.shadowOpacity = shadow.opacity
            layer.shadowRadius = shadow.radius
            layer.shadowOffset = shadow.offset
        }
    }
}
