import Foundation
import UIKit

final class KeyboardSettingsToggleButton: UIControl {
    private static let symbolPointSize: CGFloat = 18

    /// How much the icon shrinks from its usual size, below 1 under Display Zoom.
    var symbolScale: CGFloat = 1 {
        didSet {
            guard symbolScale != oldValue else { return }
            updateVisualState(animated: false)
        }
    }

    private var symbolConfiguration: UIImage.SymbolConfiguration {
        UIImage.SymbolConfiguration(pointSize: Self.symbolPointSize * symbolScale, weight: .regular)
    }

    private let backgroundView = UIView()
    private let tintOverlay = UIView()
    private let imageView = UIImageView()
    private lazy var borderRenderer = KeyboardRoundedBorderRenderer(containerView: backgroundView)

    var symbolName = "" {
        didSet {
            updateAccessibility()
            updateVisualState(animated: false)
        }
    }

    /// An image from the keyboard's assets, drawn in the button's colors.
    struct AssetIcon: Equatable {
        let name: String
        /// The side of the square the image is drawn in.
        let side: CGFloat
    }

    /// The image the button shows in its symbol's place, for a button whose icon is not a symbol.
    var assetIcon: AssetIcon? {
        didSet {
            guard assetIcon != oldValue else { return }
            updateVisualState(animated: false)
        }
    }

    private lazy var assetIconWidthConstraint = imageView.widthAnchor.constraint(equalToConstant: 0)
    private lazy var assetIconHeightConstraint = imageView.heightAnchor.constraint(equalToConstant: 0)

    var accessibilityTitle = "" {
        didSet {
            updateAccessibility()
        }
    }

    var isOn = false {
        didSet {
            guard isOn != oldValue else { return }
            updateAccessibility()
            updateVisualState(animated: true)
        }
    }

    var showsStateValue = true {
        didSet {
            updateAccessibility()
        }
    }

    var isTrackpadModeActive = false {
        didSet {
            guard isTrackpadModeActive != oldValue else { return }
            updateVisualState(animated: true)
        }
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: KeyboardStyle.cancelButtonSize, height: KeyboardStyle.cancelButtonSize)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureView()
        observeBorderAppearanceChanges()
        updateAccessibility()
        updateVisualState(animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateBorderPath()
        updateShadowPath()
    }

    override var isHighlighted: Bool {
        didSet {
            updateVisualState(animated: true)
        }
    }

    override var isEnabled: Bool {
        didSet {
            updateVisualState(animated: false)
        }
    }

    private func configureView() {
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityTraits = .button

        backgroundView.translatesAutoresizingMaskIntoConstraints = false
        backgroundView.layer.cornerRadius = KeyboardStyle.keyCornerRadius
        backgroundView.layer.masksToBounds = false
        backgroundView.backgroundColor = .clear
        backgroundView.isUserInteractionEnabled = false

        tintOverlay.translatesAutoresizingMaskIntoConstraints = false
        tintOverlay.layer.cornerRadius = KeyboardStyle.keyCornerRadius
        tintOverlay.clipsToBounds = true
        tintOverlay.isUserInteractionEnabled = false

        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = false

        addSubview(backgroundView)
        backgroundView.addSubview(tintOverlay)
        addSubview(imageView)
        _ = borderRenderer

        NSLayoutConstraint.activate([
            backgroundView.leadingAnchor.constraint(equalTo: leadingAnchor),
            backgroundView.trailingAnchor.constraint(equalTo: trailingAnchor),
            backgroundView.topAnchor.constraint(equalTo: topAnchor),
            backgroundView.bottomAnchor.constraint(equalTo: bottomAnchor),

            tintOverlay.leadingAnchor.constraint(equalTo: backgroundView.leadingAnchor),
            tintOverlay.trailingAnchor.constraint(equalTo: backgroundView.trailingAnchor),
            tintOverlay.topAnchor.constraint(equalTo: backgroundView.topAnchor),
            tintOverlay.bottomAnchor.constraint(equalTo: backgroundView.bottomAnchor),

            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    private func observeBorderAppearanceChanges() {
        registerForTraitChanges([UITraitUserInterfaceStyle.self, KeyboardThemeTrait.self]) { (self: Self, _: UITraitCollection) in
            self.updateVisualState(animated: false)
        }
    }

    private func updateVisualState(animated: Bool) {
        let colors = colorsForState(isPressed: isHighlighted, isEnabled: isEnabled)
        let resolvedBorderColor = colors.border.resolvedColor(with: traitCollection)
        let shadow = isHighlighted ? KeyboardStyle.pressedKeyShadow : KeyboardStyle.keyShadow

        let applyState = {
            self.backgroundView.transform = .identity
            self.tintOverlay.backgroundColor = KeyboardStyle.keyTintColor(colors.fill)
            self.borderRenderer.strokeColor = self.isTrackpadModeActive ? UIColor.clear.cgColor : resolvedBorderColor.cgColor
            self.backgroundView.layer.shadowColor = shadow.color.cgColor
            self.backgroundView.layer.shadowOpacity = shadow.opacity
            self.backgroundView.layer.shadowRadius = shadow.radius
            self.backgroundView.layer.shadowOffset = shadow.offset
            self.imageView.tintColor = colors.foreground
            self.imageView.alpha = self.isTrackpadModeActive ? 0 : 1
            self.imageView.image = self.assetIcon.flatMap { UIImage(named: $0.name)?.withRenderingMode(.alwaysTemplate) }
                ?? UIImage(systemName: self.symbolName, withConfiguration: self.symbolConfiguration)
        }
        updateAssetIconSize()

        if animated {
            UIView.animate(withDuration: 0.08, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                applyState()
            }
        } else {
            applyState()
        }
    }

    /// Draws an asset image in its square, shrunk with the symbols under Display Zoom; a symbol
    /// keeps its own size.
    private func updateAssetIconSize() {
        let side = (assetIcon?.side ?? 0) * symbolScale
        assetIconWidthConstraint.constant = side
        assetIconHeightConstraint.constant = side
        assetIconWidthConstraint.isActive = assetIcon != nil
        assetIconHeightConstraint.isActive = assetIcon != nil
    }

    /// Gives the shadow the key's rounded shape, so it is not worked out from the key's
    /// contents each frame.
    private func updateShadowPath() {
        backgroundView.layer.shadowPath = UIBezierPath(
            roundedRect: backgroundView.bounds,
            cornerRadius: KeyboardStyle.keyCornerRadius
        ).cgPath
    }

    private func updateBorderPath() {
        borderRenderer.updatePath(
            cornerRadius: KeyboardStyle.keyCornerRadius,
            borderWidth: KeyboardStyle.keyBorderWidth
        )
    }

    private func updateAccessibility() {
        accessibilityLabel = accessibilityTitle.isEmpty ? nil : accessibilityTitle
        accessibilityValue = showsStateValue ? (isOn ? String(localized: "On", comment: "VoiceOver value for a keyboard toolbar toggle that is turned on.") : String(localized: "Off", comment: "VoiceOver value for a keyboard toolbar toggle that is turned off.")) : nil
    }

    private func colorsForState(isPressed: Bool, isEnabled: Bool) -> (fill: UIColor, border: UIColor, foreground: UIColor) {
        if isTrackpadModeActive {
            return (
                fill: KeyboardStyle.keyFillColor,
                border: .clear,
                foreground: KeyboardStyle.keyLabelColor
            )
        }

        guard isEnabled else {
            return (
                fill: KeyboardStyle.keyDisabledFillColor,
                border: KeyboardStyle.keyDisabledBorderColor,
                foreground: KeyboardStyle.keyDisabledLabelColor
            )
        }

        if isPressed {
            return (
                fill: KeyboardStyle.keyPressedFillColor,
                border: traitCollection.userInterfaceStyle == .light ? .black : .white,
                foreground: isOn ? KeyboardStyle.pressedActiveForegroundColor(for: traitCollection) : KeyboardStyle.keyLabelColor
            )
        }

        return (
            fill: KeyboardStyle.keyFillColor,
            border: KeyboardStyle.keyBorderColor,
            foreground: isOn ? KeyboardStyle.activeForegroundColor(for: traitCollection) : KeyboardStyle.keyLabelColor
        )
    }
}
