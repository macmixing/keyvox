import SwiftUI
import UIKit

// NOTE: This file contains the proprietary KeyVox logo system
// listed in TRADEMARK.md under Excluded Proprietary Assets.

struct LogoBarView: View {
    fileprivate static let baseSize: CGFloat = 44

    let size: CGFloat
    /// Whether something hides the logo while its screen stays in place, as a full-screen cover does.
    let isCovered: Bool

    @State private var hasAppeared = false

    init(size: CGFloat = Self.baseSize, isCovered: Bool = false) {
        self.size = size
        self.isCovered = isCovered
    }

    var body: some View {
        let scale = size / Self.baseSize

        return ZStack {
            Circle()
                .fill(Color.black.opacity(0.82))
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.3), radius: 6 * scale)
            
            Circle()
                .stroke(Color.yellow.opacity(0.45), lineWidth: 2 * scale)
                .frame(width: size, height: size)
                .shadow(color: .yellow.opacity(0.35), radius: 6 * scale)
            
            Circle()
                .stroke(Color.yellow.opacity(0.6), lineWidth: 2 * scale)
                .frame(width: size, height: size)

            LogoRippleBars(isCovered: isCovered || !hasAppeared)
                .frame(width: size, height: size)
        }
        // A page swiped out of a paged view stays in its window, so the bars cannot tell on their own.
        .onAppear { hasAppeared = true }
        .onDisappear { hasAppeared = false }
    }
}

private struct LogoRippleBars: UIViewRepresentable {
    let isCovered: Bool

    func makeUIView(context: Context) -> LogoRippleBarsView {
        LogoRippleBarsView()
    }

    func updateUIView(_ view: LogoRippleBarsView, context: Context) {
        view.isCovered = isCovered
        view.applyColors(
            bar: Color.indigo.resolve(in: context.environment),
            glow: Color.yellow.resolve(in: context.environment)
        )
    }
}

/// Draws the bars as layers and hands their ripple to Core Animation, so the app does no work per frame.
/// The ripple exists only while the bars can be seen and nothing scrolls. In between, they hold the phase they stopped at,
/// and the ripple continues from it.
final class LogoRippleBarsView: UIView {
    enum Metrics {
        static let barWidth: CGFloat = 3.5
        static let barSpacing: CGFloat = 3
        static let cornerRadius: CGFloat = 2
        static let minimumBarHeight: CGFloat = 8
        static let rippleHeight: CGFloat = 10
        static let glowRadius: CGFloat = 2.2
        static let glowOpacity: Float = 0.75
        static let phaseOffsetPerBar: Double = 0.8
        static let phasePerStep: Double = 0.1
        static let stepsPerSecond: Double = 1 / 0.016
        static let ripplePeriod: Double = 2 * .pi / (phasePerStep * stepsPerSecond)
        /// Whole steps in a period, so the ripple keeps its pace of steps on every screen refresh rate.
        static let rippleSteps = Int((2 * .pi / phasePerStep).rounded())
    }

    private static let rippleKey = "ripple"

    private let now: () -> CFTimeInterval
    private let bars = (0..<5).map { _ in CAGradientLayer() }
    private var laidOutBounds: CGRect = .null
    private var laidOutDisplayScale: CGFloat = 0
    private var isSceneInBackground = false
    private var isScrolling = false
    private var scrollObserver: CFRunLoopObserver?
    private var rippleStart: CFTimeInterval = 0
    private var elapsedRipple: CFTimeInterval = 0

    var isCovered = false {
        didSet {
            guard isCovered != oldValue else { return }
            updateRipple()
        }
    }

    var isRippling: Bool {
        bars.allSatisfy { $0.animation(forKey: Self.rippleKey) != nil }
    }

    init(now: @escaping () -> CFTimeInterval = CACurrentMediaTime) {
        self.now = now
        super.init(frame: .zero)
        isUserInteractionEnabled = false

        for bar in bars {
            bar.startPoint = CGPoint(x: 0.5, y: 1)
            bar.endPoint = CGPoint(x: 0.5, y: 0)
            bar.cornerCurve = .continuous
            bar.shadowOffset = .zero
            bar.shadowOpacity = Metrics.glowOpacity
            layer.addSublayer(bar)
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sceneDidEnterBackground),
            name: UIScene.didEnterBackgroundNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sceneWillEnterForeground),
            name: UIScene.willEnterForegroundNotification,
            object: nil
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func applyColors(bar barColor: Color.Resolved, glow: Color.Resolved) {
        var topColor = barColor
        topColor.opacity *= 0.9

        withoutImplicitAnimations {
            for bar in bars {
                bar.colors = [barColor.cgColor, topColor.cgColor]
                bar.shadowColor = glow.cgColor
            }
        }
    }

    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        // SwiftUI puts a parent's opacity on the view it hosts this one in and fades each layer on its own,
        // which lets a bar's glow show through the bar. Fade the bars and their glow as one picture.
        superview?.layer.allowsGroupOpacity = true
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        isSceneInBackground = window?.windowScene?.activationState == .background
        observeScrolling()
        updateRipple()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds != laidOutBounds || traitCollection.displayScale != laidOutDisplayScale else { return }

        stopRipple()
        laidOutBounds = bounds
        laidOutDisplayScale = traitCollection.displayScale
        layOutBars()
        updateRipple()
    }

    @objc private func sceneDidEnterBackground(_ notification: Notification) {
        updateSceneState(from: notification, isInBackground: true)
    }

    @objc private func sceneWillEnterForeground(_ notification: Notification) {
        updateSceneState(from: notification, isInBackground: false)
    }

    private func updateSceneState(from notification: Notification, isInBackground: Bool) {
        guard let scene = window?.windowScene, notification.object as? UIScene === scene else { return }
        isSceneInBackground = isInBackground
        updateRipple()
    }

    /// The ripple holds still while a finger scrolls, when the main run loop is in its tracking mode.
    private func observeScrolling() {
        if let scrollObserver {
            CFRunLoopObserverInvalidate(scrollObserver)
        }
        scrollObserver = nil
        isScrolling = RunLoop.main.currentMode == .tracking
        guard window != nil else { return }

        let activities = CFRunLoopActivity.entry.rawValue | CFRunLoopActivity.exit.rawValue
        scrollObserver = CFRunLoopObserverCreateWithHandler(nil, activities, true, 0) { [weak self] observer, activity in
            guard let self else {
                CFRunLoopObserverInvalidate(observer)
                return
            }
            isScrolling = activity == .entry
            updateRipple()
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), scrollObserver, CFRunLoopMode(RunLoop.Mode.tracking.rawValue as CFString))
    }

    // MARK: - Ripple

    private func updateRipple() {
        if window != nil, !laidOutBounds.isEmpty, !isSceneInBackground, !isCovered, !isScrolling {
            startRipple()
        } else {
            stopRipple()
        }
    }

    private func startRipple() {
        guard !isRippling else { return }
        rippleStart = now() - elapsedRipple

        for (index, bar) in bars.enumerated() {
            let ripple = CAKeyframeAnimation(keyPath: "bounds.size.height")
            ripple.values = (0..<Metrics.rippleSteps).map { barHeight(at: index, step: $0) }
            ripple.calculationMode = .discrete
            ripple.duration = Metrics.ripplePeriod
            ripple.timeOffset = elapsedRipple
            ripple.repeatCount = .infinity
            ripple.isRemovedOnCompletion = false
            bar.add(ripple, forKey: Self.rippleKey)
        }
    }

    private func stopRipple() {
        guard isRippling else { return }
        elapsedRipple = (now() - rippleStart).truncatingRemainder(dividingBy: Metrics.ripplePeriod)
        holdBars()
        bars.forEach { $0.removeAnimation(forKey: Self.rippleKey) }
    }

    private func holdBars() {
        let step = Int(elapsedRipple / Metrics.ripplePeriod * Double(Metrics.rippleSteps))
        withoutImplicitAnimations {
            for (index, bar) in bars.enumerated() {
                bar.bounds.size.height = barHeight(at: index, step: step)
            }
        }
    }

    // MARK: - Geometry

    private var scale: CGFloat {
        laidOutBounds.height / LogoBarView.baseSize
    }

    private func layOutBars() {
        let barStride = Metrics.barWidth + Metrics.barSpacing
        let firstBarX = laidOutBounds.midX - (CGFloat(bars.count) * barStride - Metrics.barSpacing) / 2 * scale

        withoutImplicitAnimations {
            for (index, bar) in bars.enumerated() {
                let idealMinX = firstBarX + CGFloat(index) * barStride * scale
                let minX = roundedToPixel(idealMinX)
                let maxX = roundedToPixel(idealMinX + Metrics.barWidth * scale)
                bar.bounds.size.width = maxX - minX
                bar.position = CGPoint(x: (minX + maxX) / 2, y: roundedToPixel(laidOutBounds.midY))
                bar.cornerRadius = min(Metrics.cornerRadius * scale, bar.bounds.width / 2)
                bar.shadowRadius = Metrics.glowRadius * scale
            }
        }
        holdBars()
    }

    /// Both ends of a bar sit on whole pixels, as SwiftUI places its shapes, so the bars stay crisp.
    private func barHeight(at index: Int, step: Int) -> CGFloat {
        let phase = Double(step) / Double(Metrics.rippleSteps) * 2 * .pi
        let wave = CGFloat(sin(phase + Double(index) * Metrics.phaseOffsetPerBar) * 0.5 + 0.5)
        let height = (Metrics.minimumBarHeight + wave * Metrics.rippleHeight) * scale
        return roundedToPixel(height / 2) * 2
    }

    private func roundedToPixel(_ value: CGFloat) -> CGFloat {
        let displayScale = max(laidOutDisplayScale, 1)
        return (value * displayScale).rounded() / displayScale
    }

    private func withoutImplicitAnimations(_ changes: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        changes()
        CATransaction.commit()
    }
}
