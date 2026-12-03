import SwiftUI

/// The freely swipeable shortcut guide: each page fills the screen above its own action slot,
/// with the page dots under them and an optional close button in the navigation bar. The
/// dictation shortcut guide and the Speak Anywhere steps both browse their pages in it.
struct ShortcutSetupPagerView<Page: Hashable, PageContent: View, ActionSlot: View>: View {
    @Environment(\.appHaptics) private var appHaptics

    private let pages: [Page]
    @Binding private var selectedPage: Page
    private let showsCloseButton: Bool
    private let onClose: () -> Void
    private let pageContent: (Page) -> PageContent
    private let actionSlot: (Page) -> ActionSlot

    init(
        pages: [Page],
        selectedPage: Binding<Page>,
        showsCloseButton: Bool,
        onClose: @escaping () -> Void,
        @ViewBuilder pageContent: @escaping (Page) -> PageContent,
        @ViewBuilder actionSlot: @escaping (Page) -> ActionSlot
    ) {
        self.pages = pages
        _selectedPage = selectedPage
        self.showsCloseButton = showsCloseButton
        self.onClose = onClose
        self.pageContent = pageContent
        self.actionSlot = actionSlot
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.screenBackground
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    GeometryReader { pagerGeometry in
                        pager(in: pagerGeometry)
                    }

                    AppPageIndicator(
                        pageCount: pages.count,
                        selectedIndex: selectedPageIndex,
                        onNavigate: handlePageIndicatorNavigation
                    )
                    .padding(.top, 12)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity)
                }
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("")
                        .font(.appFont(22))
                }

                if showsCloseButton {
                    if #available(iOS 26.0, *) {
                        ToolbarItem(placement: .topBarTrailing) {
                            closeButton
                        }
                        .sharedBackgroundVisibility(.hidden)
                    } else {
                        ToolbarItem(placement: .topBarTrailing) {
                            closeButton
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .interactiveDismissDisabled()
    }

    private var selectedPageIndex: Int {
        pages.firstIndex(of: selectedPage) ?? 0
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.58))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Close", comment: "VoiceOver label for the button that closes the dictation shortcut setup."))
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
                    VStack(spacing: 0) {
                        pageContent(page)

                        actionBar(for: page)
                    }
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

    private func actionBar(for page: Page) -> some View {
        actionSlot(page)
            .accessibilitySortPriority(1)
            .padding(.horizontal, 20)
            .appReadableWidth(horizontalPadding: 20)
            .padding(.top, 8)
    }

    private func close() {
        appHaptics.light()
        onClose()
    }

    private func handlePageIndicatorNavigation(_ direction: AppPageIndicator.NavigationDirection) {
        let destinationIndex = switch direction {
        case .previous:
            selectedPageIndex - 1
        case .next:
            selectedPageIndex + 1
        }
        guard pages.indices.contains(destinationIndex) else { return }

        appHaptics.light()
        withAnimation(.easeInOut(duration: 0.32)) {
            selectedPage = pages[destinationIndex]
        }
    }
}
