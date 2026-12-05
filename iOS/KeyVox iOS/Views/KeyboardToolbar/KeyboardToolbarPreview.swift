import KeyVoxTypingLanguageCatalog
import SwiftUI

/// The picture of the user's keyboard toolbar that the Toolbar screen edits: a rounded tray in the
/// keyboard's own backdrop holding the toolbar's row over the top letter row of the keyboard the
/// user has, in the phone's current appearance and the user's keyboard theme.
struct KeyboardToolbarPreview: View {
    private static let rowGapAboveLetters: CGFloat = 13
    private static let topPadding: CGFloat = 10
    private static let sidePadding: CGFloat = 4
    private static let cornerRadius: CGFloat = 16

    @ObservedObject var editor: KeyboardToolbarEditor
    let look: KeyboardToolbarLook
    let vibe: KeyboardToolbarVibeTitle
    let motion: KeyboardToolbarMotion
    let letterRow: LetterKeyRow?
    let nudgeCount: Int

    var body: some View {
        VStack(spacing: Self.rowGapAboveLetters) {
            KeyboardToolbarPreviewRow(
                editor: editor,
                look: look,
                vibe: vibe,
                motion: motion,
                trayDepthBelowRow: Self.rowGapAboveLetters + KeyboardToolbarLetterRow.visibleHeight,
                nudgeCount: nudgeCount
            )
            // Drawn over the letter row, so a lifted key and its shadow are never under it.
            .zIndex(1)

            KeyboardToolbarLetterRow(row: letterRow, look: look, spacing: KeyboardToolbarPreviewRow.spacing)
        }
        .padding(.top, Self.topPadding)
        .padding(.horizontal, Self.sidePadding)
        .background {
            RoundedRectangle(cornerRadius: Self.cornerRadius)
                .fill(look.backdrop)
                .overlay {
                    RoundedRectangle(cornerRadius: Self.cornerRadius)
                        .strokeBorder(AppTheme.cardStroke, lineWidth: 1)
                }
                .contentShape(Rectangle())
                .onTapGesture { editor.tapBackground() }
        }
        .animation(.easeInOut(duration: 0.25), value: look)
    }
}
