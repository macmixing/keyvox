import SwiftUI

/// The look panel's text size row: a smaller and a larger button with a dot for each size between
/// them, filled up to the chosen one.
struct SpeakReaderTextSizeRow: View {
    @Binding var textSize: SpeakReaderTextSize

    @Environment(\.appHaptics) private var appHaptics

    var body: some View {
        HStack(spacing: 6) {
            stepButton(
                systemImage: "textformat.size.smaller",
                target: textSize.smaller,
                accessibilityLabel: SpeakReaderCopy.smallerText
            )

            HStack(spacing: 9) {
                ForEach(SpeakReaderTextSize.allCases) { size in
                    Circle()
                        .fill(size.pointSize <= textSize.pointSize ? Color.yellow : Color.white.opacity(0.22))
                        .frame(width: 7, height: 7)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)

            stepButton(
                systemImage: "textformat.size.larger",
                target: textSize.larger,
                accessibilityLabel: SpeakReaderCopy.largerText
            )
        }
    }

    private func stepButton(
        systemImage: String,
        target: SpeakReaderTextSize?,
        accessibilityLabel: String
    ) -> some View {
        Button {
            guard let target else { return }
            appHaptics.selection()
            textSize = target
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .speakReaderLookTile(isEnabled: target != nil)
        }
        .buttonStyle(.plain)
        .disabled(target == nil)
        .frame(width: 84)
        .accessibilityLabel(accessibilityLabel)
    }
}
