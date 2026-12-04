import SwiftUI

struct AppTintedScrollIndicator: View {
    private static let width: CGFloat = 3
    private static let outlineWidth: CGFloat = 1
    private static let minimumThumbHeight: CGFloat = 24
    private static let trailingTouchClearance: CGFloat = 12
    private static let overflowThreshold: CGFloat = 1

    let metrics: AppScrollMetrics
    let tint: Color
    /// Drawn around the thumb, which then sits its outline's width in from the edge; nil for none.
    var outline: Color? = nil

    var body: some View {
        GeometryReader { geometry in
            let thumbHeight = thumbHeight(for: geometry.size.height)

            Capsule()
                .fill(tint.opacity(0.92))
                .frame(width: Self.width, height: thumbHeight)
                .background {
                    if let outline, thumbHeight > 0 {
                        Capsule()
                            .fill(outline)
                            .padding(-Self.outlineWidth)
                    }
                }
                .padding(.trailing, outline == nil ? 0 : Self.outlineWidth)
                .offset(y: thumbOffset(for: geometry.size.height))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        .frame(width: Self.trailingTouchClearance)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func showsIndicator(trackHeight: CGFloat) -> Bool {
        metrics.contentHeight > metrics.visibleHeight + Self.overflowThreshold
            && trackHeight > Self.overflowThreshold
    }

    private func thumbHeight(for trackHeight: CGFloat) -> CGFloat {
        guard showsIndicator(trackHeight: trackHeight) else { return 0 }
        let proportionalHeight = trackHeight * (metrics.visibleHeight / metrics.contentHeight)
        return min(trackHeight, max(Self.minimumThumbHeight, proportionalHeight))
    }

    private func thumbOffset(for trackHeight: CGFloat) -> CGFloat {
        let availableTrackDistance = max(trackHeight - thumbHeight(for: trackHeight), 0)
        return availableTrackDistance * metrics.scrollProgress
    }
}
