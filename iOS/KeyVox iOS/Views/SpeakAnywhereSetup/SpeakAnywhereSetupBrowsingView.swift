import SwiftUI

/// The Speak Anywhere shortcut steps on their own, opened from Speak settings: freely swipeable
/// with close always available, like the dictation shortcut guide opened from its settings.
struct SpeakAnywhereSetupBrowsingView: View {
    @Environment(\.appHaptics) private var appHaptics
    @EnvironmentObject private var hingePresence: AppHingePresence
    @StateObject private var setupController = SpeakAnywhereSetupController()
    @State private var selectedPage = SpeakAnywhereSetupPage.shortcutIntro

    let onClose: () -> Void

    var body: some View {
        ShortcutSetupPagerView(
            pages: SpeakAnywhereSetupPage.pages(hasActionButton: hingePresence.hasActionButton),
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
        .onChange(of: hingePresence.hasActionButton) { _, hasActionButton in
            selectedPage = selectedPage.shownPage(hasActionButton: hasActionButton)
        }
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
