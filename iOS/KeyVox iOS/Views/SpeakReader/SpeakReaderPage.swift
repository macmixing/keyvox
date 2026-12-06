import SwiftUI

/// The Speak reader's page: the transcript in one centered column, in the chosen look, behind the
/// tinted scroll indicator. The system insets its text below the navigation toolbar and lets it
/// scroll on under the toolbar and the status bar, where it fades out toward the top of the screen.
struct SpeakReaderPage: View {
    let text: String
    let textSize: SpeakReaderTextSize
    let theme: SpeakReaderTheme
    let font: SpeakReaderFont
    let lineSpacing: SpeakReaderLineSpacing

    var body: some View {
        GeometryReader { geometry in
            scrollView(in: geometry)
        }
    }

    /// The toolbar keeps its place while the page scrolls.
    @ViewBuilder
    private func scrollView(in geometry: GeometryProxy) -> some View {
        if #available(iOS 27.0, *) {
            transcript(in: geometry)
                .toolbarMinimizationBehavior(.never, for: .navigationBar)
        } else {
            transcript(in: geometry)
        }
    }

    private func transcript(in geometry: GeometryProxy) -> some View {
        let margin = SpeakReaderLayout.pageMargin(forReaderWidth: geometry.size.width)

        return AppTintedScrollView(
            contentInsets: EdgeInsets(
                top: ScreenshotCapture.reader ? 242 : 14,
                leading: margin,
                bottom: 28,
                trailing: margin
            ),
            minimumHeight: 0,
            maximumHeight: .infinity,
            indicatorOutline: theme.isLight ? theme.textColor : nil,
            edgeFadeLength: SpeakReaderLayout.edgeFadeLength,
            topUnderlap: geometry.safeAreaInsets.top
        ) {
            Text(text)
                .font(font.font(size: textSize.pointSize))
                .lineSpacing(lineSpacing.addedSpacing(for: font, textSize: textSize))
                .foregroundStyle(theme.textColor)
                .multilineTextAlignment(.leading)
                .textSelection(.enabled)
                .frame(maxWidth: SpeakReaderLayout.columnWidth(for: textSize), alignment: .leading)
                .frame(maxWidth: .infinity)
        }
    }
}
