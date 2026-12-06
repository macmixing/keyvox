import Foundation
import UIKit

final class KeyboardSpeakButton: UIControl {
    /// The Speak mark's square, about the size of the speaker symbol the key showed before.
    private static let iconSize: CGFloat = 22

    /// How much the icon shrinks from its usual size, below 1 under Display Zoom.
    var symbolScale: CGFloat = 1 {
        didSet {
            guard symbolScale != oldValue else { return }
            updateIconSize()
            updateVisualState(animated: false)
        }
    }

    private let backgroundView = UIView()
    private let tintOverlay = UIView()
    private let iconBaseImage = UIImage(named: "speak-mark")
    private let imageView = UIImageView()
    private lazy var imageWidthConstraint = imageView.widthAnchor.constraint(equalToConstant: Self.iconSize)
    private lazy var imageHeightConstraint = imageView.heightAnchor.constraint(equalToConstant: Self.iconSize)
    private var lastRasterizedIconPixelSize = CGSize.zero
    private var lastRasterizedIconColor: UIColor?
    private lazy var borderRenderer = KeyboardRoundedBorderRenderer(containerView: backgroundView)

    var isTrackpadModeActive = false {
        didSet {
            updateVisualState(animated: true)
        }
    }

    var isSpeaking = false {
        didSet {
            updateAccessibility()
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
        updateIconImageIfNeeded(for: currentForegroundColor())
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
            imageWidthConstraint,
            imageHeightConstraint,
        ])
    }

    private func observeBorderAppearanceChanges() {
        registerForTraitChanges([UITraitUserInterfaceStyle.self, KeyboardThemeTrait.self]) { (self: Self, _: UITraitCollection) in
            self.resetIconImageCache()
            self.updateVisualState(animated: false)
        }
    }

    private func updateVisualState(animated: Bool) {
        let isPressed = isSpeaking || isHighlighted
        let colors = colorsForState(isPressed: isPressed, isEnabled: isEnabled)
        let resolvedBorderColor = colors.border.resolvedColor(with: traitCollection)
        let shadow = isPressed ? KeyboardStyle.pressedKeyShadow : KeyboardStyle.keyShadow

        let applyState = {
            self.backgroundView.transform = .identity
            self.tintOverlay.backgroundColor = KeyboardStyle.keyTintColor(colors.fill)
            self.borderRenderer.strokeColor = self.isTrackpadModeActive ? UIColor.clear.cgColor : resolvedBorderColor.cgColor
            self.backgroundView.layer.shadowColor = shadow.color.cgColor
            self.backgroundView.layer.shadowOpacity = shadow.opacity
            self.backgroundView.layer.shadowRadius = shadow.radius
            self.backgroundView.layer.shadowOffset = shadow.offset
            self.updateIconImageIfNeeded(for: colors.foreground)
            self.imageView.alpha = self.isTrackpadModeActive ? 0 : 1
        }

        if animated {
            UIView.animate(withDuration: 0.08, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                applyState()
            }
        } else {
            applyState()
        }
    }

    private func updateIconSize() {
        imageWidthConstraint.constant = Self.iconSize * symbolScale
        imageHeightConstraint.constant = Self.iconSize * symbolScale
        setNeedsLayout()
    }

    private func currentForegroundColor() -> UIColor {
        colorsForState(isPressed: isSpeaking || isHighlighted, isEnabled: isEnabled).foreground
    }

    private func resetIconImageCache() {
        lastRasterizedIconPixelSize = .zero
        lastRasterizedIconColor = nil
    }

    private func updateIconImageIfNeeded(for tintColor: UIColor) {
        let size = imageView.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        guard let iconBaseImage else { return }

        let scale = window?.screen.scale ?? UIScreen.main.scale
        let pixelSize = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let resolvedTintColor = tintColor.resolvedColor(with: traitCollection)
        guard pixelSize != lastRasterizedIconPixelSize ||
                lastRasterizedIconColor?.isEqual(resolvedTintColor) != true else {
            return
        }

        // Rasterize the PDF mark before display; live template-vector tinting has crashed
        // the keyboard extension's image pipeline on some devices.
        let rendererFormat = UIGraphicsImageRendererFormat(for: traitCollection)
        rendererFormat.opaque = false
        rendererFormat.scale = scale

        let rasterizedImage = UIGraphicsImageRenderer(size: size, format: rendererFormat).image { _ in
            let rect = CGRect(origin: .zero, size: size)
            iconBaseImage.withRenderingMode(.alwaysOriginal).draw(in: rect)
            resolvedTintColor.setFill()
            UIRectFillUsingBlendMode(rect, .sourceIn)
        }

        lastRasterizedIconPixelSize = pixelSize
        lastRasterizedIconColor = resolvedTintColor
        imageView.image = rasterizedImage.withRenderingMode(.alwaysOriginal)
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
        accessibilityLabel = String(localized: "Speak copied text", comment: "VoiceOver label for the keyboard button that reads copied text aloud.")
        accessibilityValue = isSpeaking ? String(localized: "Active", comment: "VoiceOver value for the keyboard's speak button while copied text is being read aloud.") : String(localized: "Inactive", comment: "VoiceOver value for the keyboard's speak button when nothing is being read aloud.")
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
                foreground: KeyboardStyle.keyLabelColor
            )
        }

        return (
            fill: KeyboardStyle.keyFillColor,
            border: KeyboardStyle.keyBorderColor,
            foreground: KeyboardStyle.keyLabelColor
        )
    }
}
