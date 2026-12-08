import SwiftUI

/// The measurements of a full-screen page: its text column, its margins, and its look panel.
enum PageLayout {
    /// The text column's width in text sizes, which keeps a line near 66 characters of the app's
    /// own typeface.
    private static let columnWidthInTextSizes: CGFloat = 29
    /// The width a page is wide from.
    private static let widePageWidth: CGFloat = 600

    static let edgeFadeLength: CGFloat = 28
    static let lookPanelWidth: CGFloat = 300
    static let lookPanelCornerRadius: CGFloat = 34

    /// The widest the text column gets at a text size; narrower pages hold it to their margins.
    static func columnWidth(for textSize: PageTextSize) -> CGFloat {
        min(columnWidthInTextSizes * textSize.pointSize, AppTheme.readableContentWidth)
    }

    static func pageMargin(forPageWidth width: CGFloat) -> CGFloat {
        width < widePageWidth ? 24 : 32
    }
}
