import KeyVoxClips
import SwiftUI

/// A clip's shape drawn in its color.
struct ClipShapeIcon: View {
    static let side: CGFloat = 24
    static let symbolSize: CGFloat = 17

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
