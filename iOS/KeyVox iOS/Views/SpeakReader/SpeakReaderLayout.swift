import SwiftUI

/// The measurements of the Speak reader: its text column, its margins, and its dock and look panel.
enum SpeakReaderLayout {
    /// The text column's width in text sizes, which keeps a line near 66 characters of the app's
    /// own typeface.
    private static let columnWidthInTextSizes: CGFloat = 29
    /// The width a reader is wide from.
    private static let wideReaderWidth: CGFloat = 600

    static let edgeFadeLength: CGFloat = 28
    static let barButtonSize: CGFloat = 44
    /// How far the page-colored patch behind the top bar's buttons reaches past them, fading out.
    static let barBackdropFeather: CGFloat = 6
    static let dockMaximumWidth: CGFloat = 640
    static let dockSideMargin: CGFloat = 12
    static let lookPanelWidth: CGFloat = 300

    /// The widest the text column gets at a text size; narrower readers hold it to their margins.
    static func columnWidth(for textSize: SpeakReaderTextSize) -> CGFloat {
        min(columnWidthInTextSizes * textSize.pointSize, AppTheme.readableContentWidth)
    }

    static func pageMargin(forReaderWidth width: CGFloat) -> CGFloat {
        width < wideReaderWidth ? 24 : 32
    }

    static func barSideMargin(for horizontalSizeClass: UserInterfaceSizeClass?) -> CGFloat {
        horizontalSizeClass == .regular ? 14 : 6
    }

    /// Whether the top controls sit beside the system's status items, inside the top safe area
    /// inset, instead of under it. That takes a top leading corner the status items leave free and
    /// an inset tall enough for the controls. The system has no report of where it draws its
    /// status items; on the inner display of an open foldable iPhone, which it reports as a hinge
    /// and a display regular in both width and height, it draws them at the top trailing corner.
    static func controlsSitBesideStatusItems(
        topInset: CGFloat,
        hasHinge: Bool,
        horizontalSizeClass: UserInterfaceSizeClass?,
        verticalSizeClass: UserInterfaceSizeClass?
    ) -> Bool {
        hasHinge
            && horizontalSizeClass == .regular
            && verticalSizeClass == .regular
            && topInset >= barButtonSize
    }

    /// How far above the safe area's top edge the top controls sit: centered in the top inset when
    /// they sit beside the status items, and not at all when they sit under it.
    static func controlsRise(topInset: CGFloat, sitBesideStatusItems: Bool) -> CGFloat {
        sitBesideStatusItems ? (topInset + barButtonSize) / 2 : 0
    }
}
