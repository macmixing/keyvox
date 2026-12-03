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
                    ShortcutSetupPagingView(pages: pages, selectedPage: $selectedPage) { page in
                        VStack(spacing: 0) {
                            pageContent(page)

                            actionBar(for: page)
                        }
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
            .shortcutSetupNavigationBar(showsCloseButton: showsCloseButton, onClose: close)
        }
        .interactiveDismissDisabled()
    }

    private var selectedPageIndex: Int {
        pages.firstIndex(of: selectedPage) ?? 0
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
