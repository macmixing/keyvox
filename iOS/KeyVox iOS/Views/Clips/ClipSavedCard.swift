import KeyVoxClips
import SwiftUI

/// The card Scratch shows after a new clip is kept: a title with the clip's shape in its color
/// and one line on using the clip from the keyboard, with Add to Toolbar while Clips is off the
/// keyboard toolbar, and Close. It always wears the app's dark card look, whatever the page's
/// theme.
struct ClipSavedCard: View {
    /// What the card shows, decided as it appears.
    struct Model: Equatable {
        let shape: ClipShape
        let color: ClipColor
        /// Whether Clips was off the keyboard toolbar, so the card offers to add it.
        let offersToolbarSetup: Bool
    }

    /// The widest the card grows, so a wide page does not stretch it into a long, empty bar.
    private static var maximumWidth: CGFloat { 440 }
    private static var leadingPadding: CGFloat { 14 }
    /// The card's trailing padding, which Close's own room fills out.
    private static var trailingPadding: CGFloat { 6 }

    let model: Model
    let onAddToToolbar: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center, spacing: 8) {
                        Text(ClipsCopy.clipSavedTitle)
                            .font(.appFont(16, variant: .medium))
                            .foregroundStyle(.white)
                            .accessibilityAddTraits(.isHeader)

                        ClipShapeIcon(shape: model.shape, color: model.color.darkColor)
                    }

                    Text(model.offersToolbarSetup ? ClipsCopy.clipSavedSetupMessage : ClipsCopy.clipSavedKeyboardMessage)
                        .font(.appFont(14, variant: .light))
                        .foregroundStyle(.white.opacity(0.78))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.58))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(PageCopy.close)
            }

            if model.offersToolbarSetup {
                // Add to Toolbar keeps the room from the card's edge that the words keep on theirs.
                AppActionButton(
                    title: KeyboardToolbarCopy.addToToolbarTitle,
                    style: .primary,
                    size: .compact,
                    action: onAddToToolbar
                )
                .padding(.trailing, Self.leadingPadding - Self.trailingPadding)
            }
        }
        .padding(.leading, Self.leadingPadding)
        .padding(.trailing, Self.trailingPadding)
        .padding(.vertical, 12)
        .background {
            RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous)
                .fill(AppTheme.screenBackground)
                .overlay {
                    RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous)
                        .fill(AppTheme.cardFill)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous)
                        .stroke(AppTheme.cardStroke, lineWidth: 1)
                }
        }
        .frame(maxWidth: Self.maximumWidth)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .padding(.bottom, 16)
    }
}
