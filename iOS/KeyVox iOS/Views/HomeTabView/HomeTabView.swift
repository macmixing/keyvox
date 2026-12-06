import SwiftUI
import KeyVoxPromotions

struct HomeTabView: View {
    private enum TTSStatusTransition {
        static let fadeDuration = 0.2
        static let revealDelayNanoseconds: UInt64 = 200_000_000
    }

    @Environment(\.appHaptics) var appHaptics
    @EnvironmentObject var audioModeCoordinator: AudioModeCoordinator
    @EnvironmentObject private var transcriptionManager: TranscriptionManager
    @EnvironmentObject var ttsManager: TTSManager
    @EnvironmentObject var pocketTTSModelManager: PocketTTSModelManager
    @EnvironmentObject var ttsPurchaseController: TTSPurchaseController
    @EnvironmentObject var settingsStore: AppSettingsStore
    @EnvironmentObject private var weeklyWordStatsStore: WeeklyWordStatsStore
    @EnvironmentObject var keyVoxSpeakIntroController: KeyVoxSpeakIntroController
    @EnvironmentObject private var promotionCenter: PromotionCenter
    /// Keeps Home still at the bottom while the promotion carousel gets shorter during a swipe.
    @State private var bottomHold = ScrollBottomHold()
    @State var showsTTSPreparationSlot = false
    @State var isTTSPreparationSlotExpanded = false
    @State var isTTSPreparationVisible = false
    @State var ttsPreparationRevealToken = UUID()
    @State var ttsPreparationCollapseTask: Task<Void, Never>?
    @State var showsTTSTranscriptPanelContainer = false
    @State var isTTSTranscriptPanelContentVisible = false
    @State var ttsTranscriptRevealTask: Task<Void, Never>?
    @State var ttsTranscriptCollapseTask: Task<Void, Never>?
    @State var isTTSReaderPresented = ScreenshotCapture.reader
    @State var hasReachedBackgroundSafeStateThisPlayback = false
    @State var mountsBackgroundSafetyWarningRow = false
    @State var showsBackgroundSafetyWarningRow = false
    @State var mountedTTSWarningText: String?
    @State var showsPrimaryTTSStatusRow = true
    @State var ttsStatusTransitionTask: Task<Void, Never>?
    @Binding var pendingDownloadConfirmation: PendingDownloadConfirmation?
    @StateObject var downloadNetworkMonitor = OnboardingDownloadNetworkMonitor()
    @StateObject var ttsAudioShareController = TTSAudioShareController()
    @AppStorage(
        UserDefaultsKeys.App.isTTSTranscriptExpanded,
        store: SharedPaths.appGroupUserDefaults()
    ) private var savedTTSTranscriptExpanded = false

    var isTTSTranscriptExpanded: Bool {
        get { ScreenshotCapture.speakPlaying || savedTTSTranscriptExpanded }
        nonmutating set {
            if !ScreenshotCapture.speakPlaying { savedTTSTranscriptExpanded = newValue }
        }
    }

    var body: some View {
        AppScrollScreen(additionalTopContentInset: AppScreenContentInset.tabPageTop, bottomHold: bottomHold) {
            VStack(alignment: .leading, spacing: 16) {
                if !ScreenshotCapture.speakComposed {
                    weeklyStatsSection
                }
                speakClipboardSection
                if !ScreenshotCapture.speakComposed {
                    lastTranscriptionSection
                    if !ScreenshotCapture.showsHomeSamples {
                        promotionSection
                        #if DEBUG
                        diagnosticsSection
                        #endif
                    }
                }
            }
            .animation(.easeInOut(duration: 0.2), value: promotionCenter.currentCampaign?.id)
        }
        .toolbarVisibility(ScreenshotCapture.speakComposed ? .hidden : .automatic, for: .tabBar)
        .onAppear {
            weeklyWordStatsStore.refreshWeeklyWordStatsIfNeeded()
            syncTTSTranscriptPresentation()
        }
        .onChange(of: shouldShowExpandedTTSTranscriptPanel, initial: true) { _, _ in
            updateTTSTranscriptPresentation()
        }
        .onChange(of: ttsManager.state, initial: true) { _, _ in
            syncBackgroundSafetyWarningState()
        }
        .onChange(of: ttsManager.isBackgroundSafe, initial: true) { _, _ in
            syncBackgroundSafetyWarningState()
        }
        .onChange(of: ttsManager.isReplayingCachedPlayback, initial: true) { _, _ in
            syncBackgroundSafetyWarningState()
        }
        .onChange(of: ttsManager.isPlaybackPaused, initial: true) { _, _ in
            syncBackgroundSafetyWarningState()
        }
        .onChange(of: ttsManager.warningMessage, initial: true) { _, _ in
            syncTTSStatusRows()
        }
        .onChange(of: showsBackgroundSafetyWarning, initial: true) { _, _ in
            syncTTSStatusRows()
        }
        .onDisappear {
            ttsPreparationRevealToken = UUID()
            ttsPreparationCollapseTask?.cancel()
            ttsTranscriptRevealTask?.cancel()
            ttsTranscriptCollapseTask?.cancel()
            ttsStatusTransitionTask?.cancel()
        }
    }

    @ViewBuilder
    private var weeklyStatsSection: some View {
        let wordCount = ScreenshotCapture.showsHomeSamples
            ? ScreenshotCapture.weeklyWords
            : weeklyWordStatsStore.combinedWordCount
        AppCard {
            VStack(alignment: .center, spacing: -4) {
                Text(verbatim: AppTypography.fontSupportedSpacing(wordCount.formatted()))
                    .font(.appFont(65))
                    .fontWeight(.heavy)
                    .foregroundStyle(.yellow)
                    .padding(.top, -20)
                
                Text("Words this week!", comment: "Label under the large number on the Home tab that counts words dictated this week.")
                    .font(.appFont(20))
                    .fontWeight(.bold)
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity)
            .padding(10)
        }
    }

    @ViewBuilder
    private var lastTranscriptionSection: some View {
        if ScreenshotCapture.showsHomeSamples {
            LastTranscriptionCardView(text: ScreenshotCapture.latestTranscription, isLoading: false)
        } else {
            LastTranscriptionCardView(
                text: transcriptionManager.isRecoveringInterruptedCapture ? nil : transcriptionManager.lastTranscriptionText,
                isLoading: transcriptionManager.isRecoveringInterruptedCapture
            )
        }
    }

    @ViewBuilder
    private var promotionSection: some View {
        if !promotionCenter.campaigns.isEmpty {
            IOSPromotionCarousel(
                campaigns: promotionCenter.campaigns,
                leadingCampaignID: promotionCenter.currentCampaign?.id,
                height: Binding(get: { bottomHold.heldHeight }, set: { bottomHold.setHeldHeight($0) })
            )
            .transition(.opacity)
        }
    }

    #if DEBUG
    @ViewBuilder
    private var diagnosticsSection: some View {
        AppCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Diagnostics")
                    .font(.appFont(17))
                    .foregroundStyle(.white)

                Text(statusText)
                    .font(.appFont(12))
                    .foregroundStyle(.secondary)

                if let error = transcriptionManager.lastErrorMessage {
                    Text(error)
                        .font(.appFont(12))
                        .foregroundStyle(.red)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    #endif

    private var statusText: String {
        switch transcriptionManager.state {
        case .idle:
            return "State: idle"
        case .recording:
            return "State: recording"
        case .processingCapture:
            return "State: processingCapture"
        case .transcribing:
            return "State: transcribing"
        }
    }

    private func syncBackgroundSafetyWarningState() {
        let isEligiblePlayback =
            ttsManager.state == .playing
            && ttsManager.isReplayingCachedPlayback == false
            && ttsManager.isPlaybackPaused == false

        guard isEligiblePlayback else {
            hasReachedBackgroundSafeStateThisPlayback = false
            return
        }

        if ttsManager.isBackgroundSafe {
            hasReachedBackgroundSafeStateThisPlayback = true
        }
    }

    private func syncTTSStatusRows() {
        ttsStatusTransitionTask?.cancel()

        if let ttsWarningText {
            mountedTTSWarningText = ttsWarningText
            withAnimation(.easeInOut(duration: TTSStatusTransition.fadeDuration)) {
                showsBackgroundSafetyWarningRow = false
                showsPrimaryTTSStatusRow = false
            }

            ttsStatusTransitionTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: TTSStatusTransition.revealDelayNanoseconds)
                guard Task.isCancelled == false else { return }

                mountsBackgroundSafetyWarningRow = true
                await Task.yield()

                withAnimation(.easeInOut(duration: TTSStatusTransition.fadeDuration)) {
                    showsBackgroundSafetyWarningRow = true
                }
            }
            return
        }

        withAnimation(.easeInOut(duration: TTSStatusTransition.fadeDuration)) {
            showsBackgroundSafetyWarningRow = false
        }

        ttsStatusTransitionTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: TTSStatusTransition.revealDelayNanoseconds)
            guard Task.isCancelled == false else { return }
            mountsBackgroundSafetyWarningRow = false
            mountedTTSWarningText = nil
            withAnimation(.easeInOut(duration: TTSStatusTransition.fadeDuration)) {
                showsPrimaryTTSStatusRow = true
            }
        }
    }
}

#Preview {
    HomeTabView(pendingDownloadConfirmation: .constant(nil))
        .environmentObject(AppServiceRegistry.shared.audioModeCoordinator)
        .environmentObject(AppServiceRegistry.shared.transcriptionManager)
        .environmentObject(AppServiceRegistry.shared.ttsManager)
        .environmentObject(AppServiceRegistry.shared.pocketTTSModelManager)
        .environmentObject(AppServiceRegistry.shared.ttsPurchaseController)
        .environmentObject(AppServiceRegistry.shared.settingsStore)
        .environmentObject(AppServiceRegistry.shared.speakReaderLookStore)
        .environmentObject(AppServiceRegistry.shared.weeklyWordStatsStore)
        .environmentObject(AppServiceRegistry.shared.keyVoxSpeakIntroController)
        .environmentObject(AppServiceRegistry.shared.promotionCenter)
}
