import SwiftUI
import UIKit

/// Hosts the Speak reader's look panel in its popover and says when the system has placed it,
/// before it is first drawn.
final class SpeakReaderLookPanelHostingController: UIHostingController<AnyView> {
    var onAppearing: (() -> Void)?

    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        onAppearing?()
    }
}
