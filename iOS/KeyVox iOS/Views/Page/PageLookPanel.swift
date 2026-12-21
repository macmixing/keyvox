import SwiftUI

/// A page's look panel, opened beside Reading Options on every device: text size, theme, font, and line spacing, each
/// a row of presets. It always wears the app's dark card look.
struct PageLookPanel: View {
    private static let rowHeight: CGFloat = 44

    @Binding var textSize: PageTextSize
    @Binding var theme: PageTheme
    @Binding var font: PageFont
    @Binding var lineSpacing: PageLineSpacing

    var body: some View {
        VStack(spacing: 10) {
            PageTextSizeRow(textSize: $textSize)
                .frame(height: Self.rowHeight)

            PageThemeRow(theme: $theme)
                .frame(height: Self.rowHeight)

            PageLookOptionRow(
                options: PageFont.allCases,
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

            PageLookOptionRow(
                options: PageLineSpacing.allCases,
                selection: $lineSpacing,
                accessibilityLabel: \.accessibilityName
            ) { option in
                PageLineSpacingIcon(lineSpacing: option)
            }
            .frame(height: Self.rowHeight)
        }
        .padding(12)
        .frame(width: PageLayout.lookPanelWidth)
        .environment(\.colorScheme, .dark)
        .background {
            AppTheme.screenBackground
                .overlay(AppTheme.cardFill)
        }
        .pageLookPanelEdge()
    }
}
