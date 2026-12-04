import SwiftUI

/// The Speak reader's page: the transcript in one centered column, in the chosen look, behind the
/// tinted scroll indicator. It runs to the top of the screen: its text starts below the top safe
/// area inset and whatever floats under that, and scrolls on behind both, fading out through the
/// inset so it is gone at the screen's top edge.
struct SpeakReaderPage: View {
    let text: String
    let textSize: SpeakReaderTextSize
    let theme: SpeakReaderTheme
    let font: SpeakReaderFont
    let lineSpacing: SpeakReaderLineSpacing
    /// The top safe area inset the page runs under.
    let topInset: CGFloat
    /// The height of what floats under that inset, which the text also starts below.
    let topClearance: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let margin = SpeakReaderLayout.pageMargin(forReaderWidth: geometry.size.width)

            AppTintedScrollView(
                contentInsets: EdgeInsets(top: topInset + topClearance + 14, leading: margin, bottom: 28, trailing: margin),
                minimumHeight: 0,
                maximumHeight: .infinity,
                indicatorOutline: theme.isLight ? theme.textColor : nil,
                edgeFadeLength: SpeakReaderLayout.edgeFadeLength,
                topEdgeFadeLength: max(topInset, SpeakReaderLayout.edgeFadeLength)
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
}
