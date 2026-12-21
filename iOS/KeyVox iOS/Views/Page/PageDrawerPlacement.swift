import SwiftUI

/// Where a page's drawer sits: all the room on the far side of the toolbar's buttons from the
/// screen's edge they are on, a slim margin in from the screen's edges and from the buttons.
enum PageDrawerPlacement {
    /// The drawer's frame beside the toolbar's buttons. Under a row of buttons, it reaches from
    /// just under them, or under the status items where those reach lower, as they do beside the
    /// buttons in the top row of an iPhone Duo's open inner display in portrait, to the bottom of
    /// the screen. The status items sit in the top safe area. Beside a column, from the top of the
    /// screen to the bottom, on the side with more room, ending before the strip the system keeps
    /// for the column and the status items, which is the safe area on that side. The presentation stops
    /// it above the keyboard.
    static func frame(in surroundings: PagePanelOverlayView.Surroundings) -> CGRect {
        let bounds = surroundings.bounds
        let safeAreaInsets = surroundings.safeAreaInsets
        let buttons = surroundings.buttons
        var minX = bounds.minX
        var maxX = bounds.maxX
        var minY = bounds.minY
        switch surroundings.buttonAxis {
        case .horizontal:
            minY = max(buttons.maxY, bounds.minY + safeAreaInsets.top)
        case .vertical:
            if buttons.midX >= bounds.midX {
                maxX = min(buttons.minX, bounds.maxX - safeAreaInsets.right)
            } else {
                minX = max(buttons.maxX, bounds.minX + safeAreaInsets.left)
            }
        }

        let margin = PageLayout.panelMargin
        return CGRect(
            x: minX + margin,
            y: minY + margin,
            width: max(0, maxX - minX - 2 * margin),
            height: max(0, bounds.maxY - minY - 2 * margin)
        )
    }
}
