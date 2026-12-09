import UIKit

/// Shows or hides a view that lies beneath the keys along the wave that turns the keys away or
/// back over it (`KeyboardKeyFlipWave`): while the keys turn away the view shows only where the
/// wave has passed, and while they turn back it stops showing where the wave has passed, through
/// a soft edge. With Reduce Motion the view fades instead.
final class KeyboardDrawerWaveReveal {
    private static let animationKey = "KeyboardDrawerWave"
    /// How wide the soft edge between the part that shows and the part that does not is, as a
    /// share of the view's width.
    private static let edgeShare: CGFloat = 0.2

    private weak var view: UIView?
    private var onEnd: (() -> Void)?
    /// Counts the waves started, so a wave that was cut short does not end the one after it.
    private var generation = 0

    init(view: UIView) {
        self.view = view
    }

    /// Shows the view (`shows`) or hides it along a wave going `direction`, which sets off `delay`
    /// seconds from now and crosses the view in `duration` seconds, and calls `onEnd` once the
    /// wave has crossed it or was cut short by `finish()`. The view is left drawn whole, so
    /// `onEnd` hides a view that was being hidden.
    func run(
        shows: Bool,
        direction: KeyboardKeyFlipWave.Direction,
        delay: TimeInterval,
        duration: TimeInterval,
        reduceMotion: Bool,
        onEnd: @escaping () -> Void
    ) {
        finish()
        guard let view, view.window != nil, view.bounds.isEmpty == false else {
            onEnd()
            return
        }
        generation += 1
        let generation = generation
        self.onEnd = onEnd
        let ended = { [weak self] in
            guard let self, self.generation == generation else { return }
            self.end()
        }

        if reduceMotion {
            view.alpha = shows ? 0 : 1
            UIView.animate(
                withDuration: KeyboardKeyFlipWave.crossfadeDuration,
                delay: 0,
                options: [.curveEaseInOut, .allowUserInteraction],
                animations: { view.alpha = shows ? 1 : 0 },
                completion: { _ in ended() }
            )
            return
        }

        // The mask is wider than the view by a soft edge at each end, so the edge starts and ends
        // outside the view.
        let edge = view.bounds.width * Self.edgeShare
        let mask = CAGradientLayer()
        mask.frame = view.bounds.insetBy(dx: -edge, dy: 0)
        mask.startPoint = CGPoint(x: direction == .leftToRight ? 0 : 1, y: 0.5)
        mask.endPoint = CGPoint(x: direction == .leftToRight ? 1 : 0, y: 0.5)
        // Behind the wave's front the view shows as it opens, and has stopped showing as it closes.
        mask.colors = (shows ? [UIColor.black, UIColor.clear] : [UIColor.clear, UIColor.black]).map(\.cgColor)
        let edgeLength = edge / mask.bounds.width
        let start: [NSNumber] = [0, NSNumber(value: edgeLength)]
        let end: [NSNumber] = [NSNumber(value: 1 - edgeLength), 1]
        mask.locations = end
        view.layer.mask = mask

        let wave = CABasicAnimation(keyPath: "locations")
        wave.fromValue = start
        wave.toValue = end
        wave.beginTime = mask.convertTime(CACurrentMediaTime(), from: nil) + delay
        wave.duration = duration
        wave.fillMode = .backwards
        CATransaction.begin()
        CATransaction.setCompletionBlock(ended)
        mask.add(wave, forKey: Self.animationKey)
        CATransaction.commit()
    }

    /// Ends a wave under way at once.
    func finish() {
        guard onEnd != nil else { return }
        generation += 1
        end()
    }

    private func end() {
        view?.layer.mask = nil
        view?.layer.removeAllAnimations()
        view?.alpha = 1
        let onEnd = onEnd
        self.onEnd = nil
        onEnd?()
    }
}
