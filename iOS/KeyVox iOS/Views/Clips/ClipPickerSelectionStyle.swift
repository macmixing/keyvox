import SwiftUI

/// How the chosen tile in the clip editor's shape and color pickers is drawn on a page look, so
/// it stands out on the page with no hue of its own beside the clip colors: white with a black
/// shape on a dark page, and on a light page a slightly darker shade of the page itself, a touch
/// of black over it, with the shape in the clip's own color.
struct ClipPickerSelectionStyle {
    /// How much black darkens the page under the chosen tile on a light page.
    private static let lightPageShade: Double = 0.12

    /// The chosen tile's color.
    let tileColor: Color
    /// The color the chosen shape is drawn in; the clip's own color when nil.
    let shapeColor: Color?

    init(theme: PageTheme) {
        if theme.isLight {
            tileColor = .black.opacity(Self.lightPageShade)
            shapeColor = nil
        } else {
            tileColor = .white
            shapeColor = .black
        }
    }
}
