import KeyVoxClips
import UIKit

/// One tile of the keyboard's Clips drawer, drawn as a key: a starred clip, washed in its color
/// with a bar of it along the leading edge, its shape in its color, and one line of its text; or
/// Scratch, in the special keys' plain fill, with its mark, its name, and one line of its text.
final class KeyboardClipsDrawerTileView: UIControl {
    /// What a tile shows.
    struct Model: Equatable {
        enum Icon: Equatable {
            /// A clip's shape, by its symbol name.
            case symbol(String)
            /// An image from the keyboard's assets.
            case asset(String)
        }

        /// The clip the tile stands for; nil for Scratch.
        let clipID: UUID?
        let icon: Icon
        /// The clip's color; nil for Scratch, which has none.
        let color: ClipColor?
        /// A name shown in front of the text.
        let name: String?
        let text: String
    }

    private enum Metrics {
        static let horizontalPadding: CGFloat = 14
        static let barWidth: CGFloat = 3
        /// How strongly the clip's color is laid over the key fill.
        static let colorWashOpacity: CGFloat = 0.16
        /// The side of the square an asset image is drawn in, inside the icon's own square.
        static let assetIconSide: CGFloat = 20
        /// How strongly a tile shows while another one is lifted to move.
        static let restingOpacity: CGFloat = 0.4
    }

    let model: Model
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

    /// Whether the tile stands back while another one is lifted.
    var isResting = false {
        didSet {
            guard isResting != oldValue else { return }
            alpha = isResting ? Metrics.restingOpacity : 1
        }
    }

    private let backgroundView = UIView()
    private let liftBackingView = UIView()
    private let fillView = UIView()
    private let colorWashView = UIView()
    private let barView = UIView()
    private let iconView = UIImageView()
    private let nameLabel = UILabel()
    private let textLabel = UILabel()
    private lazy var borderRenderer = KeyboardRoundedBorderRenderer(containerView: backgroundView)

    init(model: Model, textFont: @escaping (CGFloat) -> UIFont) {
        self.model = model
        self.textFont = textFont
        super.init(frame: .zero)
        configureView()
        updateContents()
        updateVisualState()
        registerForTraitChanges([UITraitUserInterfaceStyle.self, KeyboardThemeTrait.self]) { (self: Self, _: UITraitCollection) in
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
        barView.frame = CGRect(
            x: effectiveUserInterfaceLayoutDirection == .rightToLeft ? bounds.width - Metrics.barWidth : 0,
            y: 0,
            width: Metrics.barWidth,
            height: bounds.height
        )
        borderRenderer.updatePath(cornerRadius: KeyboardStyle.keyCornerRadius, borderWidth: KeyboardStyle.keyBorderWidth)
        backgroundView.layer.shadowPath = UIBezierPath(
            roundedRect: bounds,
            cornerRadius: KeyboardStyle.keyCornerRadius
        ).cgPath

        // The icon, the name when there is one, then the text, in a row from the leading edge.
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let spacing = ClipRowLook.iconTextSpacing * sizeScale
        let content = bounds.insetBy(dx: Metrics.horizontalPadding * sizeScale, dy: 0)
        var leading = content.minX
        func place(_ view: UIView, width: CGFloat, height: CGFloat) {
            let x = isRightToLeft ? bounds.width - leading - width : leading
            view.frame = CGRect(x: x, y: bounds.midY - height / 2, width: width, height: height).integral
            leading += width + spacing
        }
        let iconSide = ClipRowLook.iconSide * sizeScale
        place(iconView, width: iconSide, height: iconSide)
        if nameLabel.isHidden == false {
            let nameSize = nameLabel.sizeThatFits(content.size)
            place(nameLabel, width: min(nameSize.width, max(content.maxX - leading, 0)), height: nameSize.height)
        }
        place(textLabel, width: max(content.maxX - leading, 0), height: textLabel.sizeThatFits(content.size).height)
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
        iconView.isUserInteractionEnabled = false
        nameLabel.isHidden = model.name == nil
        nameLabel.text = model.name
        nameLabel.textColor = KeyboardStyle.keyLabelColor
        textLabel.text = model.text
        textLabel.lineBreakMode = .byTruncatingTail
        // Scratch's text reads as the page's contents beside its name; a clip's text is the tile.
        textLabel.textColor = model.name == nil ? KeyboardStyle.keyLabelColor : KeyboardStyle.secondaryLabelColor

        addSubview(backgroundView)
        backgroundView.addSubview(liftBackingView)
        backgroundView.addSubview(fillView)
        fillView.addSubview(colorWashView)
        fillView.addSubview(barView)
        addSubview(iconView)
        addSubview(nameLabel)
        addSubview(textLabel)
        _ = borderRenderer
    }

    /// Draws the icon and sets the typefaces at the tile's size.
    private func updateContents() {
        switch model.icon {
        case let .symbol(name):
            iconView.contentMode = .center
            iconView.image = UIImage(
                systemName: name,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: ClipRowLook.symbolSize * sizeScale)
            )
        case let .asset(name):
            let side = Metrics.assetIconSide * sizeScale
            iconView.contentMode = .center
            iconView.image = UIImage(named: name)?
                .withRenderingMode(.alwaysTemplate)
                .preparingThumbnail(of: CGSize(width: side, height: side))?
                .withRenderingMode(.alwaysTemplate)
        }
        nameLabel.font = KeyboardTypography.font(ClipRowLook.textSize * sizeScale, variant: .medium)
        textLabel.font = textFont(ClipRowLook.textSize * sizeScale)
    }

    private func updateVisualState() {
        let fill: UIColor
        if isHighlighted || showsPress {
            fill = model.color == nil ? KeyboardStyle.specialKeyPressedFillColor : KeyboardStyle.keyPressedFillColor
        } else {
            fill = model.color == nil ? KeyboardStyle.specialKeyFillColor : KeyboardStyle.keyFillColor
        }
        fillView.backgroundColor = KeyboardStyle.keyTintColor(fill)
        // A key's fill lets the keyboard's backdrop show through it; a lifted tile is drawn on a
        // stand-in for the backdrop, so the tiles it passes over do not show through it.
        liftBackingView.backgroundColor = isLifted ? KeyboardStyle.keyBackdropStandInColor : .clear
        let clipColor = model.color?.systemColor
        colorWashView.backgroundColor = clipColor?.withAlphaComponent(Metrics.colorWashOpacity)
        barView.backgroundColor = clipColor
        iconView.tintColor = clipColor ?? KeyboardStyle.keyLabelColor
        borderRenderer.strokeColor = KeyboardStyle.keyBorderColor.resolvedColor(with: traitCollection).cgColor

        transform = isLifted ? CGAffineTransform(scaleX: liftScale, y: liftScale) : .identity
        let layer = backgroundView.layer
        layer.shadowColor = UIColor.black.cgColor
        if isLifted {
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
