import AppKit
import SwiftUI

/// A row of glowing bars whose heights follow a moving wave. Each step only moves existing layers, so the views around
/// the bars are not evaluated or drawn again.
struct WaveBarsView: NSViewRepresentable {
    struct Style: Equatable {
        let barWidth: CGFloat
        let spacing: CGFloat
        let cornerRadius: CGFloat
        /// Evenly spaced from the bottom of a bar to its top.
        let gradient: [Color]
        let glowColor: Color
        let glowRadius: CGFloat
    }

    struct Wave: Equatable {
        let barCount: Int
        let minimumHeight: CGFloat
        let heightRange: CGFloat
        let phaseOffsetPerBar: Double
        let phaseStep: Double
        let phaseWrapPeriod: Double
        let stepInterval: TimeInterval
    }

    let style: Style
    let wave: Wave
    /// The center of the view in its window, before any rounding to pixels.
    let center: CGPoint
    /// Bars hold their place while this is false and continue from there.
    let isMoving: Bool

    func makeNSView(context: Context) -> WaveBarsNSView {
        WaveBarsNSView(style: style, wave: wave, center: center, isMoving: isMoving)
    }

    func updateNSView(_ nsView: WaveBarsNSView, context: Context) {
        nsView.update(style: style, wave: wave, center: center)
        nsView.isMoving = isMoving
    }
}

final class WaveBarsNSView: NSView {
    private struct Bar {
        let glow = CALayer()
        let fill = CAGradientLayer()
    }

    private var style: WaveBarsView.Style
    private var wave: WaveBarsView.Wave
    private var center: CGPoint
    /// The center the bars are rounded against. It stays put while an animation carries the view between pixels.
    private var settledCenter: CGPoint
    private var phase: Double = 0
    private var bars: [Bar] = []
    private var timer: Timer?

    var isMoving: Bool {
        didSet {
            guard isMoving != oldValue else { return }
            isMoving ? startTimer() : stopTimer()
        }
    }

    init(style: WaveBarsView.Style, wave: WaveBarsView.Wave, center: CGPoint, isMoving: Bool = true) {
        self.isMoving = isMoving
        self.style = style
        self.wave = wave
        self.center = center
        settledCenter = center
        super.init(frame: .zero)
        wantsLayer = true
        rebuildBars()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        timer?.invalidate()
    }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stopTimer()
        } else {
            placeBars()
            startTimer()
        }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        placeBars()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    override func layout() {
        super.layout()
        if isOnPixelGrid { settledCenter = center }
        placeBars()
    }

    func update(style: WaveBarsView.Style, wave: WaveBarsView.Wave, center: CGPoint) {
        let changesBars = style != self.style || wave.barCount != self.wave.barCount
        let changesInterval = wave.stepInterval != self.wave.stepInterval
        guard changesBars || wave != self.wave || center != self.center else { return }
        self.style = style
        self.wave = wave
        self.center = center
        if changesBars { rebuildBars() }
        // The view itself moves later in the same update, so the bars wait for its layout.
        needsLayout = true
        if changesInterval, timer != nil {
            stopTimer()
            startTimer()
        }
    }

    func advance() {
        phase += wave.phaseStep
        if phase >= wave.phaseWrapPeriod {
            phase -= wave.phaseWrapPeriod
        }
        placeBars()
    }

    private func startTimer() {
        guard isMoving, window != nil, timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: wave.stepInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance() }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func rebuildBars() {
        withoutImplicitAnimations {
            bars.forEach { $0.glow.removeFromSuperlayer() }
            bars = (0..<wave.barCount).map { _ in Bar() }
            for bar in bars {
                for layer in [bar.glow, bar.fill] {
                    layer.anchorPoint = .zero
                    layer.cornerCurve = .continuous
                }
                bar.fill.startPoint = CGPoint(x: 0.5, y: 1)
                bar.fill.endPoint = CGPoint(x: 0.5, y: 0)
                bar.glow.shadowOpacity = 1
                bar.glow.shadowOffset = .zero
                bar.glow.shadowRadius = style.glowRadius
                bar.glow.addSublayer(bar.fill)
                layer?.addSublayer(bar.glow)
            }
        }
        applyColors()
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            withoutImplicitAnimations {
                for bar in bars {
                    bar.fill.colors = style.gradient.map { NSColor($0).cgColor }
                    bar.glow.shadowColor = NSColor(style.glowColor).cgColor
                }
            }
        }
    }

    private var isOnPixelGrid: Bool {
        guard let scale = window?.backingScaleFactor else { return false }
        let origin = convert(bounds.origin, to: nil)
        return [origin.x, origin.y].allSatisfy { abs($0 * scale - ($0 * scale).rounded()) < 0.001 }
    }

    private func placeBars() {
        guard let scale = window?.backingScaleFactor else { return }
        withoutImplicitAnimations {
            for (index, bar) in bars.enumerated() {
                let frame = pixelAligned(barFrame(at: index), scale: scale)
                bar.glow.contentsScale = scale
                bar.glow.frame = frame
                bar.fill.frame = CGRect(origin: .zero, size: frame.size)
                let cornerRadius = min(style.cornerRadius, frame.width / 2)
                bar.glow.cornerRadius = cornerRadius
                bar.fill.cornerRadius = cornerRadius
            }
        }
    }

    /// The frame of a bar relative to the center of the view.
    private func barFrame(at index: Int) -> CGRect {
        let rippleHeight = sin(phase + Double(index) * wave.phaseOffsetPerBar) * 0.5 + 0.5
        let height = wave.minimumHeight + CGFloat(rippleHeight) * wave.heightRange
        let offset = CGFloat(index) - CGFloat(wave.barCount - 1) / 2
        return CGRect(
            x: offset * (style.barWidth + style.spacing) - style.barWidth / 2,
            y: -height / 2,
            width: style.barWidth,
            height: height
        )
    }

    /// Rounds each edge to a pixel of the window, the way SwiftUI places a shape.
    private func pixelAligned(_ frame: CGRect, scale: CGFloat) -> CGRect {
        func rounded(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
        let origin = CGPoint(x: rounded(settledCenter.x - bounds.width / 2), y: rounded(settledCenter.y - bounds.height / 2))
        let minX = rounded(settledCenter.x + frame.minX), maxX = rounded(settledCenter.x + frame.maxX)
        let minY = rounded(settledCenter.y + frame.minY), maxY = rounded(settledCenter.y + frame.maxY)
        return CGRect(x: minX - origin.x, y: minY - origin.y, width: maxX - minX, height: maxY - minY)
    }

    private func withoutImplicitAnimations(_ changes: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        changes()
        CATransaction.commit()
    }
}
