import Foundation
import SwiftUI

struct DictationShortcutSetupBrowsingView: View {
    enum Mode {
        case existingUserIntroduction
        case settingsReference
    }

    @Environment(\.appHaptics) private var appHaptics
    @EnvironmentObject private var hingePresence: AppHingePresence
    @State private var selectedPage = DictationShortcutSetupPage.shortcutIntro
    @State private var hasRequestedShortcutInstallation = false
    @State private var hasRequestedSettings = false
    @State private var errorMessage: String?

    let mode: Mode
    let onClose: () -> Void

    var body: some View {
        ShortcutSetupPagerView(
            pages: DictationShortcutSetupPage.available(hasActionButton: hasActionButton),
            selectedPage: $selectedPage,
            showsCloseButton: showsCloseButton,
            onClose: onClose
        ) { page in
            DictationShortcutSetupPageView(
                page: page,
                isActive: selectedPage == page
            )
        } actionSlot: { page in
            actionSlot(for: page)
        }
        .onAppear {
            selectedPage = .shortcutIntro
        }
        .onChange(of: hasActionButton) { _, hasActionButton in
            selectedPage = selectedPage.shownPage(hasActionButton: hasActionButton)
        }
        .alert(
            String(localized: "Unable to Complete Action", comment: "Title of the alert shown when a dictation shortcut setup action fails."),
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { isPresented in
                    if isPresented == false {
                        errorMessage = nil
                    }
                }
            )
        ) {
            Button(String(localized: "OK", comment: "Button that dismisses the dictation shortcut setup error alert."), role: .cancel) {
                errorMessage = nil
            }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var hasActionButton: Bool {
        hingePresence.hasActionButton
    }

    private var showsCloseButton: Bool {
        switch mode {
        case .existingUserIntroduction:
            finishesSetup(on: selectedPage) == false
        case .settingsReference:
            true
        }
    }

    /// Whether the button on `page` closes the setup: it's the last page and its own step is done.
    private func finishesSetup(on page: DictationShortcutSetupPage) -> Bool {
        page.next(hasActionButton: hasActionButton) == nil && (page != .addShortcut || hasRequestedShortcutInstallation)
    }

    @ViewBuilder
    private func actionSlot(for page: DictationShortcutSetupPage) -> some View {
        switch mode {
        case .existingUserIntroduction:
            AppActionButton(
                title: guidedActionTitle(for: page),
                style: .primary,
                fillsWidth: true,
                size: .compact,
                fontSize: 22,
                action: { handleGuidedAction(for: page) }
            )
        case .settingsReference:
            switch page {
            case .addShortcut:
                AppActionButton(
                    title: String(localized: "Add Shortcut", comment: "Button in the dictation shortcut setup that adds the KeyVox shortcut to the Shortcuts app."),
                    style: .primary,
                    fillsWidth: true,
                    size: .compact,
                    fontSize: 22,
                    action: addShortcut
                )
            case .actionButtonShortcutSelection:
                AppActionButton(
                    title: String(localized: "Open Settings", comment: "Button in the dictation shortcut setup that opens the Settings app. Use Apple's official name for Settings in this language."),
                    style: .primary,
                    fillsWidth: true,
                    size: .compact,
                    fontSize: 22,
                    action: openSettings
                )
            case .shortcutIntro, .actionButtonIntro, .actionButtonSettings,
                 .actionButtonShortcutOption, .actionButtonDemoPaste,
                 .actionButtonDemoHandoff:
                Color.clear
                    .frame(height: 36)
                    .accessibilityHidden(true)
            }
        }
    }

    private func guidedActionTitle(for page: DictationShortcutSetupPage) -> String {
        switch page {
        case .shortcutIntro, .actionButtonIntro:
            String(localized: "Continue", comment: "Button that moves to the next page of the dictation shortcut setup.")
        case .addShortcut:
            if hasRequestedShortcutInstallation {
                finishesSetup(on: page) ? String(localized: "Finish", comment: "Button that finishes the dictation shortcut setup.") : String(localized: "Next", comment: "Button that moves to the next page of the dictation shortcut setup.")
            } else {
                String(localized: "Add Shortcut", comment: "Button in the dictation shortcut setup that adds the KeyVox shortcut to the Shortcuts app.")
            }
        case .actionButtonSettings, .actionButtonShortcutOption:
            String(localized: "Next", comment: "Button that moves to the next page of the dictation shortcut setup.")
        case .actionButtonShortcutSelection:
            hasRequestedSettings ? String(localized: "Next", comment: "Button that moves to the next page of the dictation shortcut setup.") : String(localized: "Open Settings", comment: "Button in the dictation shortcut setup that opens the Settings app. Use Apple's official name for Settings in this language.")
        case .actionButtonDemoPaste:
            String(localized: "Next", comment: "Button that moves to the next page of the dictation shortcut setup.")
        case .actionButtonDemoHandoff:
            String(localized: "Finish", comment: "Button that finishes the dictation shortcut setup.")
        }
    }

    private func handleGuidedAction(for page: DictationShortcutSetupPage) {
        switch page {
        case .shortcutIntro, .actionButtonIntro, .actionButtonSettings,
             .actionButtonShortcutOption, .actionButtonDemoPaste:
            advance(from: page)
        case .addShortcut:
            if finishesSetup(on: page) {
                finish()
            } else if hasRequestedShortcutInstallation {
                advance(from: page)
            } else {
                hasRequestedShortcutInstallation = true
                addShortcut()
            }
        case .actionButtonShortcutSelection:
            if hasRequestedSettings {
                advance(from: page)
            } else {
                hasRequestedSettings = true
                openSettings()
            }
        case .actionButtonDemoHandoff:
            finish()
        }
    }

    private func finish() {
        appHaptics.medium()
        onClose()
    }

    private func advance(from page: DictationShortcutSetupPage) {
        guard let nextPage = page.next(hasActionButton: hasActionButton) else { return }
        appHaptics.light()
        withAnimation(.easeInOut(duration: 0.32)) {
            selectedPage = nextPage
        }
    }

    private func addShortcut() {
        appHaptics.light()
        Task {
            do {
                try await DictationShortcutInstaller.openInstallation()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func openSettings() {
        appHaptics.light()
        Task {
            guard await DictationShortcutSettingsOpener.open() else {
                errorMessage = String(localized: "The Settings app could not be opened.", comment: "Error message in the dictation shortcut setup when the Settings app could not be opened. Use Apple's official name for Settings in this language.")
                return
            }
        }
    }
}
