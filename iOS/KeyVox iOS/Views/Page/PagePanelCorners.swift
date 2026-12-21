import Observation
import SwiftUI

/// The corners of a page's panel, the look panel or a drawer, which its content, its outline, and
/// its shadow are all drawn with. The top corners are always `PageLayout.lookPanelCornerRadius`;
/// `PagePanelOverlayView` rounds the bottom ones further where the screen's own corners are rounder.
@Observable
final class PagePanelCorners {
    var bottomRadius = PageLayout.lookPanelCornerRadius

    let topRadius = PageLayout.lookPanelCornerRadius

    /// The extra room content that reaches the panel's bottom keeps from it, so bottom corners
    /// rounder than the top ones do not cut into it.
    var bottomContentInset: CGFloat { (bottomRadius - topRadius) / 2 }

    var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: topRadius,
            bottomLeadingRadius: bottomRadius,
            bottomTrailingRadius: bottomRadius,
            topTrailingRadius: topRadius,
            style: .continuous
        )
    }
}
