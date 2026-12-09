import UIKit

/// The frame clock that scrolls the keyboard's Clips drawer while a lifted clip is held past its
/// top or bottom edge, and how fast it scrolls: faster the further past the edge the clip is held,
/// up to a whole tile past it.
final class KeyboardClipsDrawerAutoscroll {
    /// How fast the list scrolls with the clip held a whole tile past an edge, in points a second.
    private static let maximumSpeed: CGFloat = 480

    /// Holds the autoscroll weakly, since a display link holds its target.
    private final class Target {
        weak var autoscroll: KeyboardClipsDrawerAutoscroll?

        @objc
        func step(_ link: CADisplayLink) {
            autoscroll?.onFrame(link.targetTimestamp - link.timestamp)
        }
    }

    /// Called each frame while running, with the time the frame lasts.
    private let onFrame: (TimeInterval) -> Void
    private var displayLink: CADisplayLink?

    init(onFrame: @escaping (TimeInterval) -> Void) {
        self.onFrame = onFrame
    }

    deinit {
        displayLink?.invalidate()
    }

    /// How far the list scrolls in `duration` with the clip held `overshoot` past an edge, negative
    /// above the top edge, for a tile `tileHeight` tall.
    static func distance(overshoot: CGFloat, tileHeight: CGFloat, duration: TimeInterval) -> CGFloat {
        guard tileHeight > 0 else { return 0 }
        let depth = min(max(overshoot / tileHeight, -1), 1)
        return depth * maximumSpeed * CGFloat(duration)
    }

    func start() {
        guard displayLink == nil else { return }
        let target = Target()
        target.autoscroll = self
        let link = CADisplayLink(target: target, selector: #selector(Target.step(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
    }
}
