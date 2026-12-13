import KeyVoxClips
import SwiftUI

/// A clip's shape drawn in its color.
struct ClipShapeIcon: View {
    static let side = ClipRowLook.iconSide
    static let symbolSize = ClipRowLook.symbolSize

    let shape: ClipShape
    let color: ClipColor

    var body: some View {
        Image(systemName: shape.symbolName)
            .font(.system(size: Self.symbolSize))
            .foregroundStyle(color.darkColor)
            .frame(width: Self.side, height: Self.side)
            .accessibilityHidden(true)
    }
}
