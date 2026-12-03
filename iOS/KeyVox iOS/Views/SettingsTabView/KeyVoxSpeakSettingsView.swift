import SwiftUI

/// KeyVox Speak's settings, opened from the KeyVox Speak row in Settings: the speak timeout,
/// the Speak Anywhere shortcut setup card, then the KeyVox Speak engine and voices card. It
/// owns the full-screen Speak Anywhere setup presentation.
struct KeyVoxSpeakSettingsView: View {
    @Environment(\.appHaptics) var appHaptics
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject var pocketTTSModelManager: PocketTTSModelManager
    @EnvironmentObject var ttsPurchaseController: TTSPurchaseController
    @EnvironmentObject var ttsPreviewPlayer: TTSPreviewPlayer
    @EnvironmentObject var settingsStore: AppSettingsStore
    @EnvironmentObject var keyVoxSpeakIntroController: KeyVoxSpeakIntroController
    @EnvironmentObject var keyVoxVibesIntroController: KeyVoxVibesIntroController
    @Binding var pendingDeletionConfirmation: SettingsPendingDeletionConfirmation?
    @Binding var pendingDownloadConfirmation: PendingDownloadConfirmation?
    @State var isTTSSectionExpanded = false
    @State var ttsExpandedContentHeight: CGFloat = 0
    @State var isSpeakAnywhereSetupPresented = false
    @StateObject var downloadNetworkMonitor = OnboardingDownloadNetworkMonitor()

    var body: some View {
        AppScrollScreen(additionalTopContentInset: AppScreenContentInset.tabPageTop) {
            VStack(alignment: .leading, spacing: 16) {
                speakTimeoutSection
                speakAnywhereSection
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
        .blocksAppReviewRequest(isSpeakAnywhereSetupPresented)
        .onChange(of: isSpeakAnywhereSetupPresented) { _, isPresented in
            guard isPresented else { return }
            deferAutomaticFeatureIntroductions()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active, isSpeakAnywhereSetupPresented else { return }
            deferAutomaticFeatureIntroductions()
        }
        .onDisappear {
            ttsPreviewPlayer.stop()
        }
        .onChange(of: isTTSSectionExpanded) { _, isExpanded in
            if isExpanded == false {
                ttsPreviewPlayer.stop()
            }
        }
        .onChange(of: pocketTTSModelManager.sharedModelInstallState, initial: true) { oldValue, newValue in
            let wasReady = {
                if case .ready = oldValue { return true }
                return false
            }()
            let isReady = {
                if case .ready = newValue { return true }
                return false
            }()

            if wasReady == false && isReady {
                withAnimation(SettingsTabView.sectionExpansionAnimation) {
                    isTTSSectionExpanded = true
                }
            }
        }
    }
}
