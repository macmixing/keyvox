import SwiftUI

/// The details that open under a gallery tile's row: the button's icon, name, and description, and
/// what can be done with it. A button off the toolbar offers Add to Toolbar; one on the toolbar
/// says so and offers Move Here while a space is highlighted. Vibes says so where it does not fit.
struct KeyboardToolbarGalleryDetails: View {
    let button: KeyboardToolbarButton
    @ObservedObject var editor: KeyboardToolbarEditor

    var body: some View {
        let isOnToolbar = editor.layout.contains(button)
        VStack(alignment: .leading, spacing: 10) {
            KeyboardToolbarButtonSummary(button: button)

            if isOnToolbar {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.yellow)
                        .accessibilityHidden(true)
                    Text(KeyboardToolbarCopy.onToolbar)
                        .font(.appFont(15, variant: .light))
                        .foregroundStyle(.white.opacity(0.7))
                }
                if editor.highlightedSpace != nil {
                    AppActionButton(
                        title: KeyboardToolbarCopy.moveHereTitle,
                        style: .secondary,
                        fillsWidth: true,
                        size: .compact,
                        height: 44,
                        fontSize: 16,
                        isEnabled: editor.fitsHighlightedSpace(button),
                        action: { editor.moveHere(button) }
                    )
                }
            } else {
                AppActionButton(
                    title: KeyboardToolbarCopy.addToToolbarTitle,
                    style: .primary,
                    fillsWidth: true,
                    size: .compact,
                    height: 44,
                    fontSize: 16,
                    isEnabled: editor.canAdd(button),
                    action: { editor.addFromGallery(button) }
                )
            }

            if showsNoRoomWarning(isOnToolbar: isOnToolbar) {
                InlineWarningRow(text: KeyboardToolbarCopy.vibesNeedsRoom)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: AppTheme.rowCornerRadius)
                .fill(AppTheme.rowFill)
                .overlay {
                    RoundedRectangle(cornerRadius: AppTheme.rowCornerRadius)
                        .strokeBorder(AppTheme.rowStroke, lineWidth: 1)
                }
        }
    }

    /// Whether the two-space button's action is off because it has no two free spaces side by side.
    private func showsNoRoomWarning(isOnToolbar: Bool) -> Bool {
        guard editor.layout.spaceCount(of: button) > 1 else { return false }
        if isOnToolbar {
            return editor.highlightedSpace != nil && editor.fitsHighlightedSpace(button) == false
        }
        return editor.canAdd(button) == false
    }
}
