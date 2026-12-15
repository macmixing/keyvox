import KeyVoxClips
import SwiftUI

/// Picks a clip's color from every color, in one row of tiles. The chosen tile is in
/// `selectionColor`.
struct ClipColorPicker: View {
    @Binding var selection: ClipColor
    let selectionColor: Color
    /// Whether the row runs against the layout direction.
    let reversed: Bool

    var body: some View {
        PageLookOptionRow(
            options: reversed ? ClipColor.allCases.reversed() : ClipColor.allCases,
            selection: $selection,
            accessibilityLabel: ClipLookCopy.name(of:),
            selectionColor: selectionColor,
            unselectedColor: .clear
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
