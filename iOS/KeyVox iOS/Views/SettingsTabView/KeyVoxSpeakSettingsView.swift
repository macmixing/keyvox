import SwiftUI

/// KeyVox Speak's settings, opened from the KeyVox Speak row in Settings: the speak timeout,
/// the Speak Anywhere shortcut setup card, then the Speak Voice card. It owns the full-screen
/// Speak Anywhere setup presentation and the full-screen voices screen the Speak Voice card opens.
struct KeyVoxSpeakSettingsView: View {
    @Environment(\.appHaptics) var appHaptics
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject var pocketTTSModelManager: PocketTTSModelManager
    @EnvironmentObject var ttsPurchaseController: TTSPurchaseController
    @EnvironmentObject var settingsStore: AppSettingsStore
    @EnvironmentObject var keyVoxSpeakIntroController: KeyVoxSpeakIntroController
    @EnvironmentObject var keyVoxVibesIntroController: KeyVoxVibesIntroController
    @State var isSpeakAnywhereSetupPresented = false
    @State var isVoicesScreenPresented = false

    var body: some View {
        AppScrollScreen(additionalTopContentInset: AppScreenContentInset.tabPageTop) {
            VStack(alignment: .leading, spacing: 16) {
                speakTimeoutSection
                ttsSection
            }
        }
        .navigationTitle(KeyVoxSpeakSettingsCopy.screenTitle)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $isSpeakAnywhereSetupPresented) {
            SpeakAnywhereSetupBrowsingView {
                isSpeakAnywhereSetupPresented = false
            }
        }
        .fullScreenCover(isPresented: $isVoicesScreenPresented) {
            SpeakVoicesScreen {
                isVoicesScreenPresented = false
            }
        }
        .blocksAppReviewRequest(isSpeakAnywhereSetupPresented || isVoicesScreenPresented)
        .onChange(of: isSpeakAnywhereSetupPresented) { _, isPresented in
            guard isPresented else { return }
            deferAutomaticFeatureIntroductions()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active, isSpeakAnywhereSetupPresented else { return }
            deferAutomaticFeatureIntroductions()
        }
    }
}
