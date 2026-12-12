import UIKit

/// Presents a page's panel on its `overlay`, which covers the presentation. Like any presented
/// screen, it puts the keyboard away while it is open and brings it back once it closes.
final class PagePanelPresentationController: UIPresentationController {
    let overlay: PagePanelOverlayView

    init(
        presentedViewController: UIViewController,
        presenting presentingViewController: UIViewController?,
        overlay: PagePanelOverlayView
    ) {
        self.overlay = overlay
        super.init(presentedViewController: presentedViewController, presenting: presentingViewController)
    }

    override var presentedView: UIView? { overlay }

    override var frameOfPresentedViewInContainerView: CGRect {
        containerView?.bounds ?? .zero
    }

    override func presentationTransitionWillBegin() {
        guard let containerView else { return }
        overlay.frame = containerView.bounds
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        containerView.addSubview(overlay)
    }

    override func dismissalTransitionDidEnd(_ completed: Bool) {
        super.dismissalTransitionDidEnd(completed)
        guard completed else { return }
        overlay.removeFromSuperview()
    }
}
