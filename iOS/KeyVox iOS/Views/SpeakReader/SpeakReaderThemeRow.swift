import SwiftUI

/// The look panel's theme row: one swatch for each theme, in its page and text colors, with a
/// yellow ring around the chosen one.
struct SpeakReaderThemeRow: View {
    private static let cornerRadius: CGFloat = 10

    @Binding var theme: SpeakReaderTheme

    @Environment(\.appHaptics) private var appHaptics

    var body: some View {
        HStack(spacing: 10) {
            ForEach(SpeakReaderTheme.allCases) { option in
                Button {
                    guard theme != option else { return }
                    appHaptics.selection()
                    theme = option
                } label: {
                    swatch(for: option)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.accessibilityName)
                .accessibilityAddTraits(theme == option ? .isSelected : [])
            }
        }
        .padding(.horizontal, 2)
    }

    private func swatch(for option: SpeakReaderTheme) -> some View {
        Image(systemName: "textformat")
            .font(.system(size: 16, weight: .regular))
            .foregroundStyle(option.textColor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .fill(option.pageColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
            )
            .padding(3)
            .overlay(
                RoundedRectangle(cornerRadius: Self.cornerRadius + 3)
                    .strokeBorder(Color.yellow, lineWidth: 2)
                    .opacity(theme == option ? 1 : 0)
            )
            .contentShape(Rectangle())
    }
}
