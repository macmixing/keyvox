import SwiftUI

/// Full-width pages swiped side to side, one at a time, that are not clipped: a page's video
/// runs on past the bottom of the pager, behind whatever sits under it. The shortcut guide and
/// the Speak sheet both page through it.
struct ShortcutSetupPagingView<Page: Hashable, PageContent: View>: View {
    private let pages: [Page]
    @Binding private var selectedPage: Page
    private let pageContent: (Page) -> PageContent

    init(
        pages: [Page],
        selectedPage: Binding<Page>,
        @ViewBuilder pageContent: @escaping (Page) -> PageContent
    ) {
        self.pages = pages
        _selectedPage = selectedPage
        self.pageContent = pageContent
    }

    var body: some View {
        GeometryReader { geometry in
            pager(in: geometry)
        }
    }

    private var selectedPageScrollPosition: Binding<Page?> {
        Binding(
            get: { selectedPage },
            set: { page in
                if let page {
                    selectedPage = page
                }
            }
        )
    }

    @ViewBuilder
    private func pager(in geometry: GeometryProxy) -> some View {
        if #available(iOS 27.0, *) {
            pagerScrollView(in: geometry)
                .scrollEdgeEffectHidden()
                .toolbarMinimizationBehavior(.never, for: .navigationBar)
        } else if #available(iOS 26.0, *) {
            pagerScrollView(in: geometry)
                .scrollEdgeEffectHidden()
        } else {
            pagerScrollView(in: geometry)
        }
    }

    private func pagerScrollView(in geometry: GeometryProxy) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(pages, id: \.self) { page in
                    pageContent(page)
                        .frame(
                            width: geometry.size.width,
                            height: geometry.size.height
                        )
                        .padding(.leading, geometry.safeAreaInsets.leading)
                        .padding(.trailing, geometry.safeAreaInsets.trailing)
                        .id(page)
                }
            }
            .scrollTargetLayout()
        }
        .ignoresSafeArea(.container, edges: .horizontal)
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: selectedPageScrollPosition)
        .scrollClipDisabled()
    }
}
