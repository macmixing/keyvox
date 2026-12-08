import SwiftUI
import UIKit

/// Hosts a page's look panel in its popover and says when the system has placed it, before it is
/// first drawn.
final class PageLookPanelHostingController: UIHostingController<AnyView> {
    var onAppearing: (() -> Void)?

    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        onAppearing?()
    }
}
