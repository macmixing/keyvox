import SwiftUI

/// The button that starts putting the Clips button on the keyboard toolbar, in the Scratch and
/// Clips introduction and in the Clips drawer: the Clips mark and its title in yellow on the
/// app's secondary button. Where it shows is up to its caller, which offers it only while Clips is
/// off the toolbar.
struct AddClipsToKeyboardButton: View {
    var fontSize: CGFloat = 14
    let action: () -> Void
    /// Grows the mark with the title at larger text sizes.
    @ScaledMetric(relativeTo: .body) private var markScale: CGFloat = 1

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image("keyvox-clips-mark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: fontSize * 1.15 * markScale, height: fontSize * 1.15 * markScale)
                    .accessibilityHidden(true)

                Text(ClipsCopy.addClipsToKeyboard)
                    .font(.appFont(fontSize))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.yellow)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(AppTheme.secondaryButtonFill)
            .overlay {
                Capsule()
                    .stroke(AppTheme.secondaryButtonStroke, lineWidth: 1)
            }
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
