import UIKit

// NOTE: This file contains the proprietary KeyVox logo system
// listed in TRADEMARK.md under Excluded Proprietary Assets.

final class KeyboardLogoBarView: UIControl {
    // Change this to resize the entire toolbar logo control.
    static let toolbarDiameter: CGFloat = 53
    static let landscapeToolbarDiameter: CGFloat = 49

    private enum Metrics {
        static let barWidth: CGFloat = 4
        static let barSpacing: CGFloat = 4
        static let micSymbolSizeRatio: CGFloat = 0.65
        static let transportSymbolSizeRatio: CGFloat = 0.48
        static let ringLineWidth: CGFloat = 2
        static let shadowRadius: CGFloat = 5
        static let barGlowRadius: CGFloat = 1.5
        static let startingSpinnerFadeDuration: TimeInterval = 0.12
        static let startingSpinnerDarkLightening: CGFloat = 0.45
    }

    /// The spinner fades most of its spokes, which the dark button swallows, so there it is the
    /// bars' indigo brought part of the way to white.
    private static let startingSpinnerColor = UIColor { traits in
        let indigo = UIColor.systemIndigo.resolvedColor(with: traits)
        guard traits.userInterfaceStyle == .dark else { return indigo }

        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard indigo.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return indigo }
        let lightening = Metrics.startingSpinnerDarkLightening
        return UIColor(
            red: red + (1 - red) * lightening,
            green: green + (1 - green) * lightening,
            blue: blue + (1 - blue) * lightening,
            alpha: alpha
        )
    }

    var microphoneStyle: KeyboardToolbarMicrophoneStyle = .largeCircle {
        didSet {
            guard microphoneStyle != oldValue else { return }
            updateSizeConstraintActivation()
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    override var intrinsicContentSize: CGSize {
        guard microphoneStyle == .largeCircle else {
            return CGSize(width: UIView.noIntrinsicMetric, height: UIView.noIntrinsicMetric)
        }
        return CGSize(
            width: widthConstraint?.constant ?? Self.toolbarDiameter,
            height: heightConstraint?.constant ?? Self.toolbarDiameter
        )
    }

    func applyToolbarDiameter(_ diameter: CGFloat) {
        guard widthConstraint?.constant != diameter || heightConstraint?.constant != diameter else { return }
        widthConstraint?.constant = diameter
        heightConstraint?.constant = diameter
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    private let glowLayer = CAShapeLayer()
    private let backgroundLayer = CAShapeLayer()
    private let innerBorderLayer = CAShapeLayer()
    private let ringLayer = CAShapeLayer()
    private let transportProgressLayer = CAShapeLayer()
    private let barLayers = (0..<5).map { _ in CAGradientLayer() }
    /// Spins while the microphone is being switched on, before there is anything to meter.
    private let startingSpinnerView = UIActivityIndicatorView(style: .medium)
    private let microphoneImageView = UIImageView()
    private let recordingStartFailureImageView = UIImageView()
    private let microphoneBaseImage = UIImage(named: "microphone-icon")
    private var widthConstraint: NSLayoutConstraint?
    private var heightConstraint: NSLayoutConstraint?

    var keyboardState: KeyboardState = .idle
    var playbackProgress: CGFloat = 0
    var indicatorPhase: AudioIndicatorPhase = .idle
    var timelineState: AudioIndicatorTimelineState = .initial
    private var barsAreVisible = false
    private var isStartingSpinnerVisible = false
    private var isAnimatingActivationTransition = false
    private var lastRasterizedMicrophonePixelSize = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureView()
        configureSizeConstraints()
        configureLayers()
        observeAppearanceChanges()
        bringSubviewToFront(microphoneImageView)
        bringSubviewToFront(recordingStartFailureImageView)
        bringSubviewToFront(startingSpinnerView)
        configureInitialPresentation()
        updateAccessibility()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let iconSide = min(bounds.width, bounds.height) * currentCenterIconSizeRatio()
        updateCenterIconImageIfNeeded(for: CGSize(width: iconSide, height: iconSide))
        microphoneImageView.bounds = CGRect(x: 0, y: 0, width: iconSide, height: iconSide)
        microphoneImageView.center = CGPoint(x: bounds.midX, y: bounds.midY)
        let failureIconSide = min(bounds.width, bounds.height) * Metrics.transportSymbolSizeRatio
        recordingStartFailureImageView.bounds = CGRect(
            x: 0,
            y: 0,
            width: failureIconSide,
            height: failureIconSide
        )
        recordingStartFailureImageView.center = CGPoint(x: bounds.midX, y: bounds.midY)
        updateLayerFrames()
    }

    private func observeAppearanceChanges() {
        registerForTraitChanges([UITraitUserInterfaceStyle.self, KeyboardThemeTrait.self]) { (self: Self, _: UITraitCollection) in
            self.refreshMicrophoneImageForCurrentTraits()
            self.updateLayerFrames()
        }
    }

    private func refreshMicrophoneImageForCurrentTraits() {
        lastRasterizedMicrophonePixelSize = .zero
        if bounds.width > 0, bounds.height > 0 {
            let iconSide = min(bounds.width, bounds.height) * currentCenterIconSizeRatio()
            updateCenterIconImageIfNeeded(for: CGSize(width: iconSide, height: iconSide))
        }
    }

    override var isHighlighted: Bool {
        didSet {
            let scale: CGFloat = isHighlighted ? 0.96 : 1.0
            UIView.animate(
                withDuration: 0.14,
                delay: 0,
                options: [.beginFromCurrentState, .allowUserInteraction],
                animations: {
                    self.transform = CGAffineTransform(scaleX: scale, y: scale)
                }
            )
        }
    }

    private func configureView() {
        backgroundColor = .clear
        translatesAutoresizingMaskIntoConstraints = false
        accessibilityTraits = [.button]

        // layoutSubviews owns the center icon geometry, including playback symbols.
        microphoneImageView.translatesAutoresizingMaskIntoConstraints = true
        microphoneImageView.contentMode = .scaleAspectFit
        microphoneImageView.tintColor = nil
        microphoneImageView.image = microphoneBaseImage?.withRenderingMode(.alwaysOriginal)
        addSubview(microphoneImageView)

        recordingStartFailureImageView.translatesAutoresizingMaskIntoConstraints = false
        recordingStartFailureImageView.contentMode = .scaleAspectFit
        recordingStartFailureImageView.tintColor = nil
        addSubview(recordingStartFailureImageView)

        startingSpinnerView.color = Self.startingSpinnerColor
        startingSpinnerView.hidesWhenStopped = true
        startingSpinnerView.isUserInteractionEnabled = false
        startingSpinnerView.alpha = 0
        addSubview(startingSpinnerView)
    }

    private func configureSizeConstraints() {
        widthConstraint = widthAnchor.constraint(equalToConstant: Self.toolbarDiameter)
        heightConstraint = heightAnchor.constraint(equalToConstant: Self.toolbarDiameter)
        updateSizeConstraintActivation()
    }

    private func updateSizeConstraintActivation() {
        let usesFixedDiameter = microphoneStyle == .largeCircle
        widthConstraint?.isActive = usesFixedDiameter
        heightConstraint?.isActive = usesFixedDiameter
    }

    private func configureLayers() {
        layer.addSublayer(backgroundLayer)
        layer.addSublayer(innerBorderLayer)
        layer.addSublayer(ringLayer)
        layer.addSublayer(transportProgressLayer)

        let indigo = UIColor.systemIndigo.cgColor
        let topIndigo = UIColor.systemIndigo.withAlphaComponent(0.9).cgColor
        for barLayer in barLayers {
            barLayer.colors = [indigo, topIndigo]
            barLayer.startPoint = CGPoint(x: 0.5, y: 1)
            barLayer.endPoint = CGPoint(x: 0.5, y: 0)
            barLayer.shadowColor = UIColor.systemYellow.cgColor
            barLayer.shadowOpacity = 0.95
            barLayer.shadowRadius = Metrics.barGlowRadius
            barLayer.shadowOffset = .zero
            layer.addSublayer(barLayer)
        }

        transportProgressLayer.fillColor = UIColor.clear.cgColor
        transportProgressLayer.strokeColor = UIColor.systemIndigo.cgColor
        transportProgressLayer.lineCap = .butt
        transportProgressLayer.strokeStart = 0
        transportProgressLayer.strokeEnd = 0
    }

    private func configureInitialPresentation() {
        microphoneImageView.isHidden = false
        microphoneImageView.alpha = 1
        microphoneImageView.transform = .identity
        recordingStartFailureImageView.isHidden = true
        recordingStartFailureImageView.alpha = 0
        recordingStartFailureImageView.transform = .identity
        barsAreVisible = false
        setBarsHidden(true)
        setBarOpacity(0)
    }

    func handleIndicatorPhaseTransition(from oldPhase: AudioIndicatorPhase, to newPhase: AudioIndicatorPhase) {
        if transportSymbolName != nil {
            isAnimatingActivationTransition = false
            barsAreVisible = false
            setBarsHidden(true)
            setBarOpacity(0)
            microphoneImageView.isHidden = false
            microphoneImageView.alpha = 1
            microphoneImageView.transform = .identity
            let iconSide = min(bounds.width, bounds.height) * currentCenterIconSizeRatio()
            updateCenterIconImageIfNeeded(for: CGSize(width: iconSide, height: iconSide))
            return
        }

        if oldPhase == .starting {
            setStartingSpinnerVisible(false)
        }

        if newPhase == .starting {
            animateMicrophoneIntoStartingSpinner()
            return
        }

        if newPhase == .idle {
            isAnimatingActivationTransition = false
            microphoneImageView.isHidden = false
            microphoneImageView.alpha = 0
            microphoneImageView.transform = CGAffineTransform(scaleX: 0.22, y: 0.22)

            UIView.animate(
                withDuration: 0.18,
                delay: 0,
                options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut],
                animations: {
                    self.microphoneImageView.alpha = 1
                    self.microphoneImageView.transform = .identity
                }
            )

            animateBars(visible: false, duration: 0.12)
            return
        }

        if oldPhase == .idle {
            animateActivationTransitionIfNeeded()
            return
        }

        barsAreVisible = true
        setBarsHidden(false)
        if oldPhase == .starting {
            // The bars come in as the spinner goes out.
            setBarOpacity(0.2)
            animateBarOpacity(to: 1, duration: 0.16)
        } else {
            setBarOpacity(1)
        }

        guard !isAnimatingActivationTransition else { return }

        let iconSide = min(bounds.width, bounds.height) * currentCenterIconSizeRatio()
        updateCenterIconImageIfNeeded(for: CGSize(width: iconSide, height: iconSide))
        microphoneImageView.alpha = 0
        microphoneImageView.isHidden = true
        microphoneImageView.transform = .identity
    }

    private func animateActivationTransitionIfNeeded() {
        guard !isAnimatingActivationTransition else { return }
        isAnimatingActivationTransition = true

        barsAreVisible = true
        setBarsHidden(false)
        setBarOpacity(0.2)

        microphoneImageView.isHidden = false
        microphoneImageView.alpha = 1
        microphoneImageView.transform = .identity
        let iconSide = min(bounds.width, bounds.height) * currentCenterIconSizeRatio()
        updateCenterIconImageIfNeeded(for: CGSize(width: iconSide, height: iconSide))

        animateBarOpacity(to: 1, duration: 0.16)

        UIView.animate(
            withDuration: 0.18,
            delay: 0,
            options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseInOut],
            animations: {
                self.microphoneImageView.alpha = 0
                self.microphoneImageView.transform = CGAffineTransform(scaleX: 0.18, y: 0.18)
            },
            completion: { _ in
                self.isAnimatingActivationTransition = false
                guard self.indicatorPhase != .idle else { return }
                self.microphoneImageView.isHidden = true
                self.microphoneImageView.alpha = 0
                self.microphoneImageView.transform = .identity
            }
        )
    }

    private func animateMicrophoneIntoStartingSpinner() {
        isAnimatingActivationTransition = false
        barsAreVisible = false
        setBarsHidden(true)
        setBarOpacity(0)
        setStartingSpinnerVisible(true)

        UIView.animate(
            withDuration: 0.14,
            delay: 0,
            options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseInOut],
            animations: {
                self.microphoneImageView.alpha = 0
                self.microphoneImageView.transform = CGAffineTransform(scaleX: 0.18, y: 0.18)
            },
            completion: { _ in
                guard self.indicatorPhase != .idle else { return }
                self.microphoneImageView.isHidden = true
                self.microphoneImageView.alpha = 0
                self.microphoneImageView.transform = .identity
            }
        )
    }

    private func setStartingSpinnerVisible(_ visible: Bool) {
        guard isStartingSpinnerVisible != visible else { return }
        isStartingSpinnerVisible = visible

        if visible {
            startingSpinnerView.startAnimating()
        }

        UIView.animate(
            withDuration: Metrics.startingSpinnerFadeDuration,
            delay: 0,
            options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseInOut],
            animations: {
                self.startingSpinnerView.alpha = visible ? 1 : 0
            },
            completion: { _ in
                guard !self.isStartingSpinnerVisible else { return }
                self.startingSpinnerView.stopAnimating()
            }
        )
    }

    func animateTransportReturnToMicrophone() {
        let iconSide = min(bounds.width, bounds.height) * currentCenterIconSizeRatio()
        updateCenterIconImageIfNeeded(for: CGSize(width: iconSide, height: iconSide))
        updateLayerFrames()

        microphoneImageView.isHidden = false
        microphoneImageView.alpha = 0
        microphoneImageView.transform = CGAffineTransform(scaleX: 0.22, y: 0.22)

        UIView.animate(
            withDuration: 0.42,
            delay: 0,
            usingSpringWithDamping: 0.72,
            initialSpringVelocity: 0.35,
            options: [.beginFromCurrentState, .allowUserInteraction],
            animations: {
                self.microphoneImageView.alpha = 1
                self.microphoneImageView.transform = .identity
            }
        )
    }

    func animateRecordingStartFailure() {
        isAnimatingActivationTransition = false
        setStartingSpinnerVisible(false)
        indicatorPhase = .idle
        timelineState = .initial
        barsAreVisible = false
        for barLayer in barLayers {
            barLayer.removeAllAnimations()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        setBarsHidden(true)
        setBarOpacity(0)
        CATransaction.commit()

        let pointSize = min(bounds.width, bounds.height) * Metrics.transportSymbolSizeRatio
        let configuration = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .heavy)
        let tintColor = UIColor.systemRed
            .withAlphaComponent(0.85)
            .resolvedColor(with: traitCollection)
        recordingStartFailureImageView.image = UIImage(
            systemName: "xmark",
            withConfiguration: configuration
        )?.withTintColor(tintColor, renderingMode: .alwaysOriginal)
        recordingStartFailureImageView.isHidden = false
        recordingStartFailureImageView.alpha = 0
        recordingStartFailureImageView.transform = CGAffineTransform(scaleX: 0.28, y: 0.28)

        microphoneImageView.isHidden = true
        microphoneImageView.alpha = 0
        microphoneImageView.transform = .identity

        UIView.animate(
            withDuration: 0.2,
            delay: 0,
            options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut],
            animations: {
                self.recordingStartFailureImageView.alpha = 1
                self.recordingStartFailureImageView.transform = .identity
            }
        )
    }

    func animateRecordingStartFailureReturn() {
        refreshMicrophoneImageForCurrentTraits()
        microphoneImageView.isHidden = false
        microphoneImageView.alpha = 0
        microphoneImageView.transform = CGAffineTransform(scaleX: 0.22, y: 0.22)

        UIView.animate(
            withDuration: 0.42,
            delay: 0,
            usingSpringWithDamping: 0.72,
            initialSpringVelocity: 0.35,
            options: [.beginFromCurrentState, .allowUserInteraction],
            animations: {
                self.recordingStartFailureImageView.alpha = 0
                self.recordingStartFailureImageView.transform = CGAffineTransform(scaleX: 0.22, y: 0.22)
                self.microphoneImageView.alpha = 1
                self.microphoneImageView.transform = .identity
            },
            completion: { _ in
                self.recordingStartFailureImageView.isHidden = true
                self.recordingStartFailureImageView.alpha = 0
                self.recordingStartFailureImageView.transform = .identity
            }
        )
    }

    private func animateBars(visible: Bool, duration: CFTimeInterval) {
        barsAreVisible = visible
        setBarsHidden(false)
        animateBarOpacity(to: visible ? 1 : 0, duration: duration)

        guard !visible else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self, self.indicatorPhase == .idle else { return }
            self.setBarsHidden(true)
        }
    }

    private func setBarsHidden(_ hidden: Bool) {
        for barLayer in barLayers {
            barLayer.isHidden = hidden
        }
    }

    private func setBarOpacity(_ opacity: Float) {
        for barLayer in barLayers {
            barLayer.opacity = opacity
        }
    }

    private func animateBarOpacity(to opacity: Float, duration: CFTimeInterval) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        setBarOpacity(opacity)
        CATransaction.commit()
    }

    func updateLayerFrames() {
        guard bounds.width > 0, bounds.height > 0 else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let minSide = min(bounds.width, bounds.height)
        // 52 is the design-size baseline for the logo proportions.
        let scale = minSide / 52
        let ringLineWidth = Metrics.ringLineWidth * scale
        let outlineInset = ringLineWidth / 2
        let innerBorderLineWidth = max(0.9 * scale, 1 / (window?.screen.scale ?? UIScreen.main.scale))
        let innerBorderInset = (ringLineWidth / 2) + (innerBorderLineWidth / 2)

        let outerPath: CGPath
        let innerBorderPath: CGPath
        let transportPath: CGPath

        if microphoneStyle == .square {
            let shapeRect = bounds.insetBy(dx: outlineInset, dy: outlineInset)
            let outerCornerRadius = max(KeyboardStyle.keyCornerRadius - outlineInset, 0)
            let innerBorderRect = shapeRect.insetBy(dx: innerBorderInset, dy: innerBorderInset)
            let innerCornerRadius = max(outerCornerRadius - innerBorderInset, 0)
            outerPath = UIBezierPath(roundedRect: shapeRect, cornerRadius: outerCornerRadius).cgPath
            innerBorderPath = UIBezierPath(roundedRect: innerBorderRect, cornerRadius: innerCornerRadius).cgPath
            transportPath = Self.clockwiseRoundedRectPath(in: shapeRect, cornerRadius: outerCornerRadius).cgPath
        } else {
            let circleRect = CGRect(
                x: bounds.midX - minSide / 2,
                y: bounds.midY - minSide / 2,
                width: minSide,
                height: minSide
            ).insetBy(dx: outlineInset, dy: outlineInset)
            let innerBorderRect = circleRect.insetBy(dx: innerBorderInset, dy: innerBorderInset)
            outerPath = UIBezierPath(ovalIn: circleRect).cgPath
            innerBorderPath = UIBezierPath(ovalIn: innerBorderRect).cgPath
            let radius = circleRect.width / 2
            let arcCenter = CGPoint(x: circleRect.midX, y: circleRect.midY)
            transportPath = UIBezierPath(
                arcCenter: arcCenter,
                radius: radius,
                startAngle: -.pi / 2,
                endAngle: (.pi * 3) / 2,
                clockwise: true
            ).cgPath
        }

        let logoBackgroundColor = KeyboardStyle.microphoneBackgroundColor.resolvedColor(with: traitCollection)

        backgroundLayer.path = outerPath
        backgroundLayer.fillColor = logoBackgroundColor.cgColor

        let lightModeInnerBorderColor = KeyboardStyle.keyBorderColor
            .resolvedColor(with: traitCollection)
            .withAlphaComponent(0.42)

        innerBorderLayer.path = innerBorderPath
        innerBorderLayer.fillColor = UIColor.clear.cgColor
        innerBorderLayer.strokeColor = traitCollection.userInterfaceStyle == .light
            ? lightModeInnerBorderColor.cgColor
            : UIColor.clear.cgColor
        innerBorderLayer.lineWidth = innerBorderLineWidth

        ringLayer.path = outerPath
        ringLayer.fillColor = UIColor.clear.cgColor
        ringLayer.strokeColor = UIColor.systemYellow.withAlphaComponent(0.6).cgColor
        ringLayer.lineWidth = ringLineWidth

        transportProgressLayer.path = transportPath
        transportProgressLayer.lineWidth = ringLineWidth
        transportProgressLayer.strokeEnd = playbackProgress
        transportProgressLayer.isHidden = keyboardState.isTTSPlaybackActive == false

        startingSpinnerView.center = CGPoint(x: bounds.midX, y: bounds.midY)
        startingSpinnerView.transform = CGAffineTransform(scaleX: scale, y: scale)

        let barWidth = Metrics.barWidth * scale
        let barSpacing = Metrics.barSpacing * scale
        let totalBarWidth = (barWidth * CGFloat(barLayers.count)) + (barSpacing * CGFloat(barLayers.count - 1))
        let startX = bounds.midX - totalBarWidth / 2

        for (index, barLayer) in barLayers.enumerated() {
            barLayer.isHidden = !barsAreVisible
            let height = barHeight(for: index, scale: scale)
            let frame = pixelAligned(
                CGRect(
                    x: startX + CGFloat(index) * (barWidth + barSpacing),
                    y: bounds.midY - height / 2,
                    width: barWidth,
                    height: height
                )
            )
            barLayer.frame = frame
            barLayer.cornerRadius = frame.width / 2
            barLayer.shadowPath = UIBezierPath(
                roundedRect: barLayer.bounds,
                cornerRadius: barLayer.cornerRadius
            ).cgPath
        }
    }

    /// Traces a rounded rectangle clockwise starting at top center (12 o'clock) so speaking
    /// progress sweeps around the outline in the same direction and from the same start point as
    /// the circular styles.
    private static func clockwiseRoundedRectPath(in rect: CGRect, cornerRadius: CGFloat) -> UIBezierPath {
        let radius = min(max(cornerRadius, 0), rect.width / 2, rect.height / 2)
        let path = UIBezierPath()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addArc(
            withCenter: CGPoint(x: rect.maxX - radius, y: rect.minY + radius),
            radius: radius,
            startAngle: -.pi / 2,
            endAngle: 0,
            clockwise: true
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
        path.addArc(
            withCenter: CGPoint(x: rect.maxX - radius, y: rect.maxY - radius),
            radius: radius,
            startAngle: 0,
            endAngle: .pi / 2,
            clockwise: true
        )
        path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
        path.addArc(
            withCenter: CGPoint(x: rect.minX + radius, y: rect.maxY - radius),
            radius: radius,
            startAngle: .pi / 2,
            endAngle: .pi,
            clockwise: true
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addArc(
            withCenter: CGPoint(x: rect.minX + radius, y: rect.minY + radius),
            radius: radius,
            startAngle: .pi,
            endAngle: (.pi * 3) / 2,
            clockwise: true
        )
        path.close()
        return path
    }

    private func updateMicrophoneImageIfNeeded(for size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        guard let microphoneBaseImage else { return }

        let scale = window?.screen.scale ?? UIScreen.main.scale
        let pixelSize = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        guard pixelSize != lastRasterizedMicrophonePixelSize else { return }

        let rendererFormat = UIGraphicsImageRendererFormat(for: traitCollection)
        rendererFormat.opaque = false
        rendererFormat.scale = scale

        let tintColor = KeyboardStyle.microphoneForegroundColor.resolvedColor(with: traitCollection)

        let rasterizedImage = UIGraphicsImageRenderer(size: size, format: rendererFormat).image { _ in
            let rect = CGRect(origin: .zero, size: size)
            microphoneBaseImage.withRenderingMode(.alwaysOriginal).draw(in: rect)
            tintColor.setFill()
            UIRectFillUsingBlendMode(rect, .sourceIn)
        }

        lastRasterizedMicrophonePixelSize = pixelSize
        microphoneImageView.image = rasterizedImage.withRenderingMode(.alwaysOriginal)
    }

    func updateCenterIconImageIfNeeded(for size: CGSize) {
        if microphoneImageView.bounds.size != size {
            setNeedsLayout()
        }

        guard let transportSymbolName else {
            updateMicrophoneImageIfNeeded(for: size)
            return
        }

        lastRasterizedMicrophonePixelSize = .zero
        let pointSize = min(size.width, size.height)
        let configuration = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .bold)
        let tintColor = UIColor.systemIndigo
            .withAlphaComponent(0.85)
            .resolvedColor(with: traitCollection)
        microphoneImageView.image = UIImage(systemName: transportSymbolName, withConfiguration: configuration)?
            .withTintColor(tintColor, renderingMode: .alwaysOriginal)
    }

    func currentCenterIconSizeRatio() -> CGFloat {
        transportSymbolName == nil ? Metrics.micSymbolSizeRatio : Metrics.transportSymbolSizeRatio
    }

    private func barHeight(for index: Int, scale: CGFloat) -> CGFloat {
        let flatHeight: CGFloat = 3 * scale
        let maxHeight: CGFloat = 30 * scale

        if indicatorPhase == .processing {
            let waveOffset = timelineState.processingPhase + Double(index) * 0.8
            let rippleHeight = sin(waveOffset) * 0.5 + 0.5
            return flatHeight + (CGFloat(rippleHeight) * (9 * scale))
        }

        guard indicatorPhase == .listening else {
            return flatHeight
        }

        let quietWaveOffset = timelineState.lowActivityPhase + Double(index) * 0.8
        let quietRipple = (sin(quietWaveOffset) * 0.5) + 0.5
        let wiggleOffset = (timelineState.lowActivityPhase * 0.9) + Double(index) * 1.35
        let ambientWiggle = (sin(wiggleOffset) * 0.5) + 0.5
        let quietLevel = min(max(timelineState.displayedLevel / 0.14, 0), 1)
        let rippleHeight = flatHeight
            + (1.2 * scale)
            + (CGFloat(quietLevel) * (0.8 * scale))
            + (CGFloat(ambientWiggle) * (0.9 * scale))
            + (CGFloat(quietRipple) * (2.0 * scale))

        let multipliers: [CGFloat] = [0.4, 0.7, 1.0, 0.7, 0.4]
        let dynamicHeight = timelineState.displayedLevel * multipliers[index] * maxHeight
        return max(rippleHeight, dynamicHeight)
    }

    private func pixelAligned(_ rect: CGRect) -> CGRect {
        let scale = window?.screen.scale ?? UIScreen.main.scale
        guard scale > 0 else { return rect }

        func align(_ value: CGFloat) -> CGFloat {
            (value * scale).rounded() / scale
        }

        return CGRect(
            x: align(rect.origin.x),
            y: align(rect.origin.y),
            width: max(align(rect.size.width), 1 / scale),
            height: max(align(rect.size.height), 1 / scale)
        )
    }

}
