import SwiftUI

/// The Speak Anywhere shortcut steps on their own, opened from Speak settings: freely swipeable
/// with close always available, like the dictation shortcut guide opened from its settings.
struct SpeakAnywhereSetupBrowsingView: View {
    @Environment(\.appHaptics) private var appHaptics
    @StateObject private var setupController = SpeakAnywhereSetupController()
    @State private var selectedPage: SpeakAnywhereSetupPage

    private let pages: [SpeakAnywhereSetupPage]
    private let onClose: () -> Void

    init(
        pages: [SpeakAnywhereSetupPage] = SpeakAnywhereSetupPage.available,
        onClose: @escaping () -> Void
    ) {
        self.pages = pages
        self.onClose = onClose
        _selectedPage = State(initialValue: pages[0])
    }

    var body: some View {
        ShortcutSetupPagerView(
            pages: pages,
            selectedPage: $selectedPage,
            showsCloseButton: true,
            onClose: onClose
        ) { page in
            SpeakAnywhereSetupPageView(
                page: page,
                isActive: selectedPage == page
            )
        } actionSlot: { page in
            actionSlot(for: page)
        }
        .showsSpeakAnywhereSetup()
        .speakAnywhereSetupErrorAlert(setupController)
    }

    @ViewBuilder
    private func actionSlot(for page: SpeakAnywhereSetupPage) -> some View {
        if let action = SpeakAnywhereSetupFlowRules.referenceAction(for: page) {
            AppActionButton(
                title: SpeakAnywhereSetupCopy.title(for: action),
                style: .primary,
                fillsWidth: true,
                size: .compact,
                fontSize: 22,
                action: { perform(action) }
            )
        } else {
            Color.clear
                .frame(height: 36)
                .accessibilityHidden(true)
        }
    }

    private func perform(_ action: SpeakAnywhereSetupFlowRules.ReferenceAction) {
        appHaptics.light()
        Task {
            switch action {
            case .addShortcut:
                await setupController.addShortcut()
            case .openSettings:
                await setupController.openActionButtonSettings()
            }
        }
    }
}
