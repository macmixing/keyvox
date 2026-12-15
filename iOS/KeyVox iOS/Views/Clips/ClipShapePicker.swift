import KeyVoxClips
import SwiftUI

/// Picks a clip's shape from every shape, in two rows of tiles, each shape drawn in the clip's
/// color. The chosen tile and its shape are drawn in `selectionStyle`.
struct ClipShapePicker: View {
    private static let rowCount = 2

    @Binding var selection: ClipShape
    let color: ClipColor
    let selectionStyle: ClipPickerSelectionStyle
    /// Whether each row runs against the layout direction.
    let reversed: Bool

    var body: some View {
        let shapes = ClipShape.allCases
        let perRow = (shapes.count + Self.rowCount - 1) / Self.rowCount
        VStack(spacing: 6) {
            ForEach(0..<Self.rowCount, id: \.self) { row in
                let rowShapes = Array(shapes.dropFirst(row * perRow).prefix(perRow))
                PageLookOptionRow(
                    options: reversed ? rowShapes.reversed() : rowShapes,
                    selection: $selection,
                    accessibilityLabel: ClipLookCopy.name(of:),
                    selectionColor: selectionStyle.tileColor,
                    unselectedColor: .clear
                ) { shape in
                    ClipShapeIcon(
                        shape: shape,
                        color: shape == selection ? selectionStyle.shapeColor ?? color.darkColor : color.darkColor
                    )
                }
                .frame(height: ClipRowLook.rowHeight)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ClipsCopy.shape)
    }
}
