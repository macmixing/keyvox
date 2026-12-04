import SwiftUI

/// The mask that fades a scroll view's content out at an edge more content continues past, and
/// leaves an edge the content has reached fully visible. A scroll view whose content runs on above
/// its top edge, under a bar, keeps that content: it fades out over the distance it runs on.
struct AppScrollEdgeFade: View {
    let metrics: AppScrollMetrics
    /// How far the fade reaches in from an edge.
    let length: CGFloat
    /// How far the content runs on above the top edge; zero keeps it inside the scroll view.
    let topUnderlap: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            if topUnderlap > 0 {
                LinearGradient(
                    colors: [.clear, .black],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: topUnderlap)
            } else {
                LinearGradient(
                    colors: [.black.opacity(metrics.isAtTop ? 1 : 0), .black],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: length)
            }

            Color.black

            LinearGradient(
                colors: [.black, .black.opacity(metrics.isAtBottom ? 1 : 0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: length)
        }
        // The mask reaches above the scroll view by as much as its content runs on there.
        .padding(.top, -topUnderlap)
        .animation(.easeInOut(duration: 0.15), value: metrics.isAtTop)
        .animation(.easeInOut(duration: 0.15), value: metrics.isAtBottom)
    }
}
