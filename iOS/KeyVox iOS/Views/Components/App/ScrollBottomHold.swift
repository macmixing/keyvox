import Observation
import SwiftUI

/// Keeps a scroll screen still while one piece of its content, the held content, gets shorter.
/// Scrolled to the bottom, the lost height would otherwise pull everything on screen down; instead
/// the same height is added after the end of the content, only as much as keeps the screen still,
/// and given back as the screen scrolls up or the held content grows again. The held content takes
/// its height from here, so its height and the added height always change in the same update.
@MainActor
@Observable
final class ScrollBottomHold {
    /// Where the bottom of the screen and the end of the content sit, in the scroll view's content.
    struct Geometry: Equatable {
        var visibleBottom: CGFloat
        var contentBottom: CGFloat
    }

    /// The height added after the end of the content.
    private(set) var addedHeight: CGFloat = 0
    /// The held content's height.
    private(set) var heldHeight: CGFloat?
    @ObservationIgnored private var geometry: Geometry?

    /// Takes the scroll view's latest geometry, giving back added height the screen no longer needs.
    func update(_ geometry: Geometry) {
        self.geometry = geometry
        let contentBottom = geometry.contentBottom - addedHeight
        let needed = max(0, geometry.visibleBottom - contentBottom)
        if needed < addedHeight { addedHeight = needed }
    }

    /// Gives the held content a new height, adding or giving back height after the content to match.
    func setHeldHeight(_ height: CGFloat?) {
        if let height, let heldHeight, height != heldHeight {
            heldContentChanged(by: height - heldHeight)
        }
        heldHeight = height
    }

    private func heldContentChanged(by change: CGFloat) {
        guard change < 0 else {
            addedHeight = max(0, addedHeight - change)
            return
        }
        guard let geometry else { return }
        let contentBottom = geometry.contentBottom - addedHeight + change
        let needed = max(0, geometry.visibleBottom - contentBottom)
        addedHeight = min(addedHeight - change, max(addedHeight, needed))
    }
}
