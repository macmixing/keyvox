import KeyVoxClips
import SwiftUI

/// Picks a clip's color from every color, in one row of tiles. The chosen tile is in
/// `selectionColor`.
struct ClipColorPicker: View {
    @Binding var selection: ClipColor
    let selectionColor: Color

    var body: some View {
        PageLookOptionRow(
            options: ClipColor.allCases,
            selection: $selection,
            accessibilityLabel: ClipLookCopy.name(of:),
            selectionColor: selectionColor
        ) { color in
            Circle()
                .fill(color.darkColor)
                .frame(width: ClipRowLook.swatchSide, height: ClipRowLook.swatchSide)
        }
        .frame(height: ClipRowLook.rowHeight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ClipsCopy.color)
    }
}
