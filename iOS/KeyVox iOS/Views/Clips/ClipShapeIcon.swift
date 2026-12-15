import KeyVoxClips
import SwiftUI

/// A clip's shape drawn in its color.
struct ClipShapeIcon: View {
    @Environment(\.displayScale) private var displayScale

    let shape: ClipShape
    let color: Color

    var body: some View {
        if let image = ClipAssetImage.render(
            named: shape.assetName(filled: true),
            side: ClipRowLook.assetSide,
            color: UIColor(color),
            scale: displayScale
        ) {
            Image(uiImage: image)
                .accessibilityHidden(true)
        }
    }
}
