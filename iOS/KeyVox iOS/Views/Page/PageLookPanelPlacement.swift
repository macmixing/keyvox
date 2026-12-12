import SwiftUI

/// Where a page's look panel sits: across the toolbar's buttons from Reading Options, clear of it
/// by `PageLayout.lookPanelGap`, under a row of buttons and to the side of a column of them, with
/// its middle as near the button's middle as the screen allows. It stays `PageLayout.panelMargin`
/// in from the screen's edges and above the keyboard while it is up.
enum PageLookPanelPlacement {
    static func frame(in surroundings: PagePanelOverlayView.Surroundings) -> CGRect {
        let size = surroundings.contentSize
        let bounds = surroundings.bounds
        let button = surroundings.buttons
        let gap = PageLayout.lookPanelGap

        var origin: CGPoint
        switch surroundings.buttonAxis {
        case .horizontal:
            origin = CGPoint(x: button.midX - size.width / 2, y: button.maxY + gap)
        case .vertical:
            let x = button.midX >= bounds.midX ? button.minX - gap - size.width : button.maxX + gap
            origin = CGPoint(x: x, y: button.midY - size.height / 2)
        }

        let margin = PageLayout.panelMargin
        let maxX = bounds.maxX - margin - size.width
        let maxY = min(bounds.maxY, surroundings.keyboardTop) - margin - size.height
        origin.x = max(bounds.minX + margin, min(origin.x, maxX))
        origin.y = max(bounds.minY + margin, min(origin.y, maxY))
        return CGRect(origin: origin, size: size)
    }
}
