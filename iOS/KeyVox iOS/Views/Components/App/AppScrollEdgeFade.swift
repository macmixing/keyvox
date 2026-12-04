import SwiftUI

/// The mask that fades a scroll view's content out at an edge more content continues past, and
/// leaves an edge the content has reached fully visible.
struct AppScrollEdgeFade: View {
    let metrics: AppScrollMetrics
    /// How far the fade reaches down from the top edge.
    let topLength: CGFloat
    /// How far the fade reaches up from the bottom edge.
    let bottomLength: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [.black.opacity(metrics.isAtTop ? 1 : 0), .black],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: topLength)

            Color.black

            LinearGradient(
                colors: [.black, .black.opacity(metrics.isAtBottom ? 1 : 0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: bottomLength)
        }
        .animation(.easeInOut(duration: 0.15), value: metrics.isAtTop)
        .animation(.easeInOut(duration: 0.15), value: metrics.isAtBottom)
    }
}
