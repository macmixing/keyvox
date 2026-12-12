import SwiftUI
import UIKit

/// Hosts a page's panel, the look panel or a drawer, and says when a presented panel is about to
/// appear, before it is first drawn. A presented panel keeps the status bar in the style of the
/// page it is presented from, which suits the page's color: the panel's own dark look would turn
/// the status bar's time and icons white over that page while the panel opens.
final class PageLookPanelHostingController: UIHostingController<AnyView> {
    var onAppearing: (() -> Void)?

    override var preferredStatusBarStyle: UIStatusBarStyle {
        presentingViewController?.preferredStatusBarStyle ?? super.preferredStatusBarStyle
    }

    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        onAppearing?()
    }
}
