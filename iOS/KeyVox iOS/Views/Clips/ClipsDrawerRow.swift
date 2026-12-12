import KeyVoxClips
import SwiftUI

/// One clip in the Clips drawer: its shape in its color, one line of its text, and its star. A tap
/// on the clip opens it, a tap on the star stars or unstars it, and a swipe to the left shows
/// Delete (`clipsDrawerSwipeToDelete`) while `showsDelete` is true.
struct ClipsDrawerRow: View {
    static let height: CGFloat = 44
    static let cornerRadius: CGFloat = 10
    private static let starSize: CGFloat = 17

    let clip: Clip
    let isStarred: Bool
    /// Whether the clip is held up over the list while it is dragged to a new place.
    var isLifted = false
    @Binding var showsDelete: Bool
    let onOpen: () -> Void
    let onToggleStar: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: ClipRowLook.iconTextSpacing) {
                ClipShapeIcon(shape: clip.shape, color: clip.color)

                Text(verbatim: clip.text)
                    .font(.appFont(ClipRowLook.textSize, variant: .light))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, 10)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)

            // A tap rather than a button, as the clip beside it is: a button fires when a swipe
            // that started on it lets go, since the star slides along under the finger.
            Image(systemName: isStarred ? "star.fill" : "star")
                .font(.system(size: Self.starSize))
                .foregroundStyle(isStarred ? Color.yellow : Color.white.opacity(0.35))
                .frame(width: Self.height, height: Self.height)
                .contentShape(Rectangle())
                .onTapGesture(perform: onToggleStar)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(isStarred ? ClipsCopy.unstar : ClipsCopy.star)
        }
        .foregroundStyle(.white.opacity(0.9))
        .frame(height: Self.height)
        .background(
            RoundedRectangle(cornerRadius: Self.cornerRadius)
                .fill(isLifted ? Color.white.opacity(0.15) : AppTheme.secondaryButtonFill)
        )
        .clipsDrawerSwipeToDelete(showsDelete: $showsDelete, isEnabled: !isLifted, onDelete: onDelete)
        .scaleEffect(isLifted ? ClipRowLook.liftScale : 1)
        .shadow(
            color: .black.opacity(isLifted ? ClipRowLook.liftShadowOpacity : 0),
            radius: ClipRowLook.liftShadowRadius,
            y: ClipRowLook.liftShadowDrop
        )
    }
}
