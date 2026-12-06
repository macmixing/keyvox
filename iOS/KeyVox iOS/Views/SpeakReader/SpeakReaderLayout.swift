import SwiftUI

/// The measurements of the Speak reader: its text column, its margins, and its dock and look panel.
enum SpeakReaderLayout {
    /// The text column's width in text sizes, which keeps a line near 66 characters of the app's
    /// own typeface.
    private static let columnWidthInTextSizes: CGFloat = 29
    /// The width a reader is wide from.
    private static let wideReaderWidth: CGFloat = 600

    static let edgeFadeLength: CGFloat = 28
    static let dockMaximumWidth: CGFloat = 640
    static let dockSideMargin: CGFloat = 12
    static let dockTopPadding: CGFloat = 10
    static let dockBottomPadding: CGFloat = 8
    static let lookPanelWidth: CGFloat = 300
    static let lookPanelCornerRadius: CGFloat = 34

    /// The widest the text column gets at a text size; narrower readers hold it to their margins.
    static func columnWidth(for textSize: SpeakReaderTextSize) -> CGFloat {
        min(columnWidthInTextSizes * textSize.pointSize, AppTheme.readableContentWidth)
    }

    static func pageMargin(forReaderWidth width: CGFloat) -> CGFloat {
        width < wideReaderWidth ? 24 : 32
    }
}
