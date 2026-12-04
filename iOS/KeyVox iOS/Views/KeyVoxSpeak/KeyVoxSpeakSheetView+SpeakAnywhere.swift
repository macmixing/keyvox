import SwiftUI

extension KeyVoxSpeakSheetView {
    /// What the sheet's bottom button does on a Speak Anywhere shortcut step.
    func speakAnywhereGuidedAction(
        for page: SpeakAnywhereSetupPage
    ) -> SpeakAnywhereSetupFlowRules.GuidedAction {
        SpeakAnywhereSetupFlowRules.guidedAction(
            for: page,
            hasRequestedShortcutInstallation: speakAnywhereSetup.hasRequestedShortcutInstallation,
            hasRequestedSettings: speakAnywhereSetup.hasRequestedSettings
        )
    }

    /// Runs a step's own action. Returns false when the button only moves on to the next page.
    func performSpeakAnywhereStepAction(for page: SpeakAnywhereSetupPage) -> Bool {
        switch speakAnywhereGuidedAction(for: page) {
        case .addShortcut:
            appHaptics.light()
            Task {
                await speakAnywhereSetup.addShortcut()
            }
            return true
        case .openSettings:
            appHaptics.light()
            Task {
                await speakAnywhereSetup.openActionButtonSettings()
            }
            return true
        case .continueToNextPage, .next:
            return false
        }
    }
}
