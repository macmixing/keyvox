import SwiftUI

enum AppScreenContentInset {
    static let tabPageTop: CGFloat = 20
}

struct AppScrollScreen<Content: View>: View {
    let content: Content
    let scrollDisabled: Bool
    let additionalTopContentInset: CGFloat
    /// Keeps the screen still while content tells it it is getting shorter.
    let bottomHold: ScrollBottomHold?

    static var sharedTopContentInset: CGFloat {
        if #available(iOS 26.0, *) {
            return -10
        } else {
            return 12
        }
    }

    init(
        scrollDisabled: Bool = false,
        additionalTopContentInset: CGFloat = 0,
        bottomHold: ScrollBottomHold? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.content = content()
        self.scrollDisabled = scrollDisabled
        self.additionalTopContentInset = additionalTopContentInset
        self.bottomHold = bottomHold
    }

    var body: some View {
        ZStack {
            AppTheme.screenBackground
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppTheme.screenPadding)
                    .appReadableWidth(horizontalPadding: AppTheme.screenPadding)
                    .padding(.bottom, bottomHold?.addedHeight ?? 0)
            }
            .onScrollGeometryChange(for: ScrollBottomHold.Geometry.self) { geometry in
                ScrollBottomHold.Geometry(
                    visibleBottom: geometry.visibleRect.maxY,
                    contentBottom: geometry.contentSize.height + geometry.contentInsets.bottom
                )
            } action: { _, geometry in
                bottomHold?.update(geometry)
            }
            .scrollDisabled(scrollDisabled)
            .contentMargins(
                .top,
                Self.sharedTopContentInset + additionalTopContentInset,
                for: .scrollContent
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .preferredColorScheme(.dark)
    }
}
