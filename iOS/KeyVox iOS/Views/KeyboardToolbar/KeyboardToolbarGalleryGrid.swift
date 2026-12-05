import SwiftUI

/// A grid of gallery tiles in equal columns, with the open tile's details directly under its row,
/// as wide as the grid, unless they open in another grid of the gallery. Four columns on iPhone; more where tiles at least
/// `KeyboardToolbarGalleryRows.minimumTileWidth` wide fit; fewer, down to two, at accessibility text
/// sizes, where the narrowest tile grows with the text.
struct KeyboardToolbarGalleryGrid: View {
    /// The identity of the open details, which the gallery scrolls into view.
    static let detailsID = "KeyboardToolbarGalleryDetails"

    let buttons: [KeyboardToolbarButton]
    @ObservedObject var editor: KeyboardToolbarEditor
    let look: KeyboardToolbarLook
    let vibe: KeyboardToolbarVibeTitle
    /// Buttons whose details open in another grid, where the same button is also shown.
    let detailsShownElsewhere: Set<KeyboardToolbarButton>

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var scaledMinimumTileWidth = KeyboardToolbarGalleryRows.minimumTileWidth
    @State private var width: CGFloat = 0

    var body: some View {
        let grid = KeyboardToolbarGalleryRows(
            buttons: buttons,
            width: width,
            minimumTileWidth: dynamicTypeSize.isAccessibilitySize
                ? scaledMinimumTileWidth
                : KeyboardToolbarGalleryRows.minimumTileWidth,
            fewestColumns: dynamicTypeSize.isAccessibilitySize ? 2 : 4
        )
        VStack(alignment: .leading, spacing: KeyboardToolbarGalleryRows.rowSpacing) {
            ForEach(grid.rows, id: \.self) { row in
                HStack(alignment: .top, spacing: KeyboardToolbarGalleryRows.columnSpacing) {
                    ForEach(row, id: \.self) { button in
                        KeyboardToolbarGalleryTile(
                            button: button,
                            look: look,
                            vibe: vibe,
                            isOnToolbar: editor.layout.contains(button),
                            isNew: editor.newButtons.contains(button),
                            showsDetails: editor.galleryDetails == button
                        ) {
                            editor.tapTile(button)
                        }
                        .frame(width: grid.width(of: button))
                    }
                }
                if let details = editor.galleryDetails, row.contains(details),
                   detailsShownElsewhere.contains(details) == false {
                    KeyboardToolbarGalleryDetails(button: details, editor: editor)
                        .id(Self.detailsID)
                        .transition(.opacity)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}
