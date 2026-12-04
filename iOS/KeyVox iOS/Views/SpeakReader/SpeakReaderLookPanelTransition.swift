import UIKit

/// How the Speak reader's look panel opens and closes: it grows out of a point and fades in as it
/// grows, and shrinks back into that point and fades out, on the spring the system's own popover
/// opens with.
enum SpeakReaderLookPanelTransition {
    private static let springDuration: TimeInterval = 0.35
    private static let springBounce: CGFloat = 0.18
    /// The scale the panel starts from and ends at: small enough to be nothing, and still a
    /// transform that can be animated.
    private static let collapsedScale: CGFloat = 0.01

    /// Grows `view` out of `anchor`, a point in the view's own bounds.
    static func grow(_ view: UIView, from anchor: CGPoint) {
        view.transform = collapsed(view, at: anchor)
        view.alpha = 0
        UIView.animate(springDuration: springDuration, bounce: springBounce) {
            view.transform = .identity
            view.alpha = 1
        }
    }

    /// Shrinks `view` into `anchor`, a point in the view's own bounds, and then calls `completion`.
    static func shrink(_ view: UIView, into anchor: CGPoint, completion: @escaping () -> Void) {
        UIView.animate(springDuration: springDuration, bounce: springBounce) {
            view.transform = collapsed(view, at: anchor)
            view.alpha = 0
        } completion: { _ in
            completion()
        }
    }

    /// The view scaled down to nothing around `anchor`, which stays where it is.
    private static func collapsed(_ view: UIView, at anchor: CGPoint) -> CGAffineTransform {
        let offset = CGPoint(x: anchor.x - view.bounds.midX, y: anchor.y - view.bounds.midY)
        return CGAffineTransform(translationX: offset.x, y: offset.y)
            .scaledBy(x: collapsedScale, y: collapsedScale)
            .translatedBy(x: -offset.x, y: -offset.y)
    }
}
