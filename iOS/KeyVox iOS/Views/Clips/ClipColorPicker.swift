import KeyVoxClips
import SwiftUI

/// Picks a clip's color from every color, in one row of tiles. The chosen tile is in
/// `selectionColor`.
struct ClipColorPicker: View {
    private static let swatchSide: CGFloat = 22

    @Binding var selection: ClipColor
    let selectionColor: Color

    var body: some View {
        PageLookOptionRow(
            options: ClipColor.allCases,
            selection: $selection,
            accessibilityLabel: ClipsCopy.name(of:),
            selectionColor: selectionColor
        ) { color in
            Circle()
                .fill(color.darkColor)
                .frame(width: Self.swatchSide, height: Self.swatchSide)
        }
        .frame(height: ClipsDrawerRow.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ClipsCopy.color)
    }
}
