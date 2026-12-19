import KeyVoxClips
import SwiftUI

/// The card Scratch shows once, after the person's first clip is kept: the clip's shape in its
/// color beside a title and one line on using the clip from the keyboard, with Add to Toolbar
/// while Clips is off the keyboard toolbar, and Close. It always wears the app's dark card look,
/// whatever the page's theme.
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

    let model: Model
    let onAddToToolbar: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ClipShapeIcon(shape: model.shape, color: model.color.darkColor)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(ClipsCopy.clipSavedTitle)
                    .font(.appFont(16, variant: .medium))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)

                Text(model.offersToolbarSetup ? ClipsCopy.clipSavedSetupMessage : ClipsCopy.clipSavedKeyboardMessage)
                    .font(.appFont(14, variant: .light))
                    .foregroundStyle(.white.opacity(0.78))
                    .fixedSize(horizontal: false, vertical: true)

                if model.offersToolbarSetup {
                    AppActionButton(
                        title: KeyboardToolbarCopy.addToToolbarTitle,
                        style: .primary,
                        size: .compact,
                        action: onAddToToolbar
                    )
                    .padding(.top, 8)
                }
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
        .padding(.leading, 14)
        .padding(.trailing, 6)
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
