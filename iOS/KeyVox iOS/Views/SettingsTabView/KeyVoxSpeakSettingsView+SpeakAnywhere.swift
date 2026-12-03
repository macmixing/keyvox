import Foundation
import SwiftUI

extension KeyVoxSpeakSettingsView {
    /// The Speak Anywhere row of the Speak settings card, which opens the shortcut setup steps.
    @ViewBuilder
    var speakAnywhereRow: some View {
        SettingsRow(
            assetIcon: "speak-mark",
            title: KeyVoxSpeakSettingsCopy.speakAnywhereTitle,
            description: KeyVoxSpeakSettingsCopy.speakAnywhereDescription
        ) {
            AppActionButton(
                title: String(localized: "Set Up", comment: "Button on the Speak Anywhere row in KeyVox Speak settings that opens the Speak Anywhere shortcut setup steps."),
                style: .primary,
                size: .compact,
                fontSize: 15
            ) {
                isSpeakAnywhereSetupPresented = true
            }
        }
    }

    /// The steps send people to the Shortcuts app and Settings. Coming back must not bring up a
    /// feature introduction over them, so those wait for a later launch.
    func deferAutomaticFeatureIntroductions() {
        keyVoxVibesIntroController.markDeferredUntilNextEligibleLaunch()
        keyVoxVibesIntroController.cancelPendingPresentation()
        keyVoxSpeakIntroController.markDeferredUntilNextEligibleLaunch()
        keyVoxSpeakIntroController.cancelPendingPresentation()
    }
}
