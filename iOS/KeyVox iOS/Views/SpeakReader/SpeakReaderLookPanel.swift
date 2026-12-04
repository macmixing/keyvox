import SwiftUI

/// The Speak reader's look panel, a popover on every device: text size, theme, font, and line
/// spacing, each a row of presets. It always wears the app's dark card look.
struct SpeakReaderLookPanel: View {
    private static let rowHeight: CGFloat = 44

    @Binding var textSize: SpeakReaderTextSize
    @Binding var theme: SpeakReaderTheme
    @Binding var font: SpeakReaderFont
    @Binding var lineSpacing: SpeakReaderLineSpacing

    var body: some View {
        VStack(spacing: 10) {
            SpeakReaderTextSizeRow(textSize: $textSize)
                .frame(height: Self.rowHeight)

            SpeakReaderThemeRow(theme: $theme)
                .frame(height: Self.rowHeight)

            SpeakReaderLookOptionRow(
                options: SpeakReaderFont.allCases,
                selection: $font,
                accessibilityLabel: \.displayName
            ) { option in
                Text(verbatim: option.displayName)
                    .font(option.font(size: 15))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 6)
            }
            .frame(height: Self.rowHeight)

            SpeakReaderLookOptionRow(
                options: SpeakReaderLineSpacing.allCases,
                selection: $lineSpacing,
                accessibilityLabel: \.accessibilityName
            ) { option in
                SpeakReaderLineSpacingIcon(lineSpacing: option)
            }
            .frame(height: Self.rowHeight)
        }
        .padding(12)
        .frame(width: SpeakReaderLayout.lookPanelWidth)
        .environment(\.colorScheme, .dark)
        .presentationBackground {
            AppTheme.screenBackground
                .overlay(AppTheme.cardFill)
        }
        .presentationCompactAdaptation(.popover)
    }
}
