import UIKit

/// The keys turning away to show a drawer that lies beneath them, and turning back over it, shown
/// by the key flip (`KeyboardKeyFlipTransition`): a wave crosses the keys and each turns edge-on
/// about its upright middle, as a door on its hinge, and another wave brings them back, each going
/// the way its caller says. A turn that starts while another still plays carries on from how the
/// keys look at that moment. With Reduce Motion the keys fade.
extension KeyboardKeyGridView {
    /// Turns the keys away in a wave going `direction`, and calls `onEnd` once they are out of
    /// sight, or at once when `animated` is false or the keys are not on screen. The keys take no
    /// touches from the start.
    func turnKeysAway(direction: KeyboardKeyFlipWave.Direction, animated: Bool, onEnd: @escaping () -> Void) {
        resetInteractionState()
        isUserInteractionEnabled = false
        guard animated, canTurnKeys else {
            keyFlipTransition.finish()
            onEnd()
            return
        }
        let keys = keyViews.filter { $0.isHidden == false }
        keyFlipTransition.run(
            outgoing: keys,
            incoming: [],
            in: self,
            duration: KeyboardKeyFlipWave.turnAwayDuration,
            reduceMotion: UIAccessibility.isReduceMotionEnabled,
            from: keyFlipTransition.isRunning ? keyFlipTransition.appearances(of: keys) : [:],
            turn: { [size = bounds.size] _, frame in
                KeyboardKeyFlipWave.KeyTurn(
                    timing: KeyboardKeyFlipWave.timing(
                        forKeyAt: CGPoint(x: frame.midX, y: frame.midY),
                        in: size,
                        direction: direction
                    ),
                    axis: KeyboardKeyFlipWave.drawerAxis
                )
            },
            onEnd: onEnd
        )
    }

    /// Turns the keys back in, in a wave going `direction`, or shows them at once when `animated`
    /// is false or they are not on screen. The keys take touches from the start.
    func turnKeysBack(direction: KeyboardKeyFlipWave.Direction, animated: Bool) {
        isUserInteractionEnabled = isContentHidden == false
        guard animated, canTurnKeys else {
            keyFlipTransition.finish()
            return
        }
        let keys = keyViews.filter { $0.isHidden == false }
        keyFlipTransition.run(
            outgoing: [],
            incoming: keys,
            in: self,
            duration: KeyboardKeyFlipWave.turnInDuration,
            reduceMotion: UIAccessibility.isReduceMotionEnabled,
            from: keyFlipTransition.isRunning ? keyFlipTransition.appearances(of: keys) : [:],
            turn: { [size = bounds.size] _, frame in
                KeyboardKeyFlipWave.KeyTurn(
                    timing: KeyboardKeyFlipWave.turnInTiming(
                        forKeyAt: CGPoint(x: frame.midX, y: frame.midY),
                        in: size,
                        direction: direction
                    ),
                    axis: KeyboardKeyFlipWave.drawerAxis
                )
            },
            onEnd: {}
        )
    }

    /// Whether the keys are on screen, where a turn can be seen.
    private var canTurnKeys: Bool {
        window != nil && isContentHidden == false && bounds.isEmpty == false
    }
}
