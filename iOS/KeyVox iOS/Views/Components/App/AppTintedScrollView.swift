import SwiftUI

struct AppTintedScrollView<Content: View>: View {
    let content: Content
    let contentInsets: EdgeInsets
    let minimumHeight: CGFloat
    let maximumHeight: CGFloat
    let indicatorTint: Color
    /// Outlines the indicator so it stays visible on a light background; nil for none.
    let indicatorOutline: Color?
    /// How far the content fades out at an edge more content continues past; zero for no fade.
    let edgeFadeLength: CGFloat
    /// How far the content fades out at the top edge when that differs from the bottom; nil for
    /// the same length.
    let topEdgeFadeLength: CGFloat?

    @State private var scrollMetrics = AppScrollMetrics.zero

    init(
        contentInsets: EdgeInsets,
        minimumHeight: CGFloat,
        maximumHeight: CGFloat,
        indicatorTint: Color = .yellow,
        indicatorOutline: Color? = nil,
        edgeFadeLength: CGFloat = 0,
        topEdgeFadeLength: CGFloat? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.content = content()
        self.contentInsets = contentInsets
        self.minimumHeight = minimumHeight
        self.maximumHeight = maximumHeight
        self.indicatorTint = indicatorTint
        self.indicatorOutline = indicatorOutline
        self.edgeFadeLength = edgeFadeLength
        self.topEdgeFadeLength = topEdgeFadeLength
    }

    var body: some View {
        ScrollView {
            content
        }
        .scrollIndicators(.hidden)
        .contentMargins(.all, contentInsets, for: .scrollContent)
        .frame(
            minHeight: minimumHeight,
            maxHeight: maximumHeight,
            alignment: .top
        )
        .onScrollGeometryChange(for: AppScrollMetrics.self) { geometry in
            let visibleRect = geometry.visibleRect
            let maximumVisibleMinY = max(0, geometry.contentSize.height - visibleRect.height)

            return AppScrollMetrics(
                contentHeight: geometry.contentSize.height,
                visibleHeight: visibleRect.height,
                visibleMinY: min(max(visibleRect.minY, 0), maximumVisibleMinY),
                maximumVisibleMinY: maximumVisibleMinY
            )
        } action: { _, newMetrics in
            scrollMetrics = newMetrics
        }
        .mask {
            AppScrollEdgeFade(
                metrics: scrollMetrics,
                topLength: topEdgeFadeLength ?? edgeFadeLength,
                bottomLength: edgeFadeLength
            )
        }
        .overlay(alignment: .topTrailing) {
            AppTintedScrollIndicator(metrics: scrollMetrics, tint: indicatorTint, outline: indicatorOutline)
        }
    }
}
