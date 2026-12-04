import Foundation
import SwiftUI

enum TTSPreparationPresentationPolicy {
    static func showsProgress(
        state: KeyVoxTTSState,
        progress: Double,
        visibleThreshold: Double,
        isWarmStart: Bool
    ) -> Bool {
        guard state == .preparing || state == .generating else { return false }
        return isWarmStart || progress >= visibleThreshold
    }

    static func showsSpinner(
        state: KeyVoxTTSState,
        progress: Double,
        visibleThreshold: Double,
        isWarmStart: Bool
    ) -> Bool {
        guard state == .preparing || state == .generating else { return false }
        return showsProgress(
            state: state,
            progress: progress,
            visibleThreshold: visibleThreshold,
            isWarmStart: isWarmStart
        ) == false
    }
}

extension HomeTabView {
    var ttsPreparationSlotHeight: CGFloat {
        12
    }

    var ttsPreparationSlotAnimationDurationSeconds: Double {
        0.2
    }

    private var ttsPreparationVisibleProgressThreshold: Double {
        0.02
    }

    private var ttsPreparationRevealDelaySeconds: Double {
        showsTTSPreparationProgress ? 0.02 : 0.5
    }

    private var ttsPreparationFadeOutWaitNanoseconds: UInt64 {
        240_000_000
    }

    @ViewBuilder
    var ttsVoiceShortcutLabel: some View {
        if showsHomePlaybackVoiceShortcut == false {
            Text(effectiveTTSVoice.displayName)
                .font(.appFont(15, variant: .light))
                .foregroundStyle(.yellow)
        } else {
            PlaybackVoicePickerMenu(
                voices: installedPlaybackVoices,
                selection: installedVoiceSelection
            ) {
                Text(homePlaybackVoiceSummaryText)
                    .font(.appFont(15, variant: .light))
                    .foregroundStyle(.yellow)
            }
        }
    }

    /// The preparation progress bar in the slot that opens for it, in the Speak card and in the
    /// Speak reader's dock.
    @ViewBuilder
    var ttsPreparationProgressSlot: some View {
        if showsTTSPreparationSlot {
            Color.clear
                .frame(
                    height: isTTSPreparationSlotExpanded ? ttsPreparationSlotHeight : 0,
                    alignment: .top
                )
                .overlay(alignment: .top) {
                    ProgressView(value: ttsManager.preparationProgress)
                        .progressViewStyle(KeyVoxProgressStyle(fillColor: .yellow))
                        .frame(height: ttsPreparationSlotHeight)
                        .opacity(isTTSPreparationVisible ? 1 : 0)
                }
                .allowsHitTesting(isTTSPreparationVisible)
                .accessibilityHidden(!isTTSPreparationVisible)
                .animation(.easeInOut(duration: ttsPreparationSlotAnimationDurationSeconds), value: isTTSPreparationSlotExpanded)
        }
    }

    var showsHomePlaybackVoiceShortcut: Bool {
        installedPlaybackVoices.count > 1
    }

    var installedPlaybackVoices: [AppSettingsStore.TTSVoice] {
        pocketTTSModelManager.installedVoices()
    }

    var installedVoiceSelection: Binding<AppSettingsStore.TTSVoice> {
        Binding(
            get: {
                if installedPlaybackVoices.contains(settingsStore.ttsVoice) {
                    return settingsStore.ttsVoice
                }

                return installedPlaybackVoices.first ?? settingsStore.ttsVoice
            },
            set: { newValue in
                guard installedPlaybackVoices.contains(newValue) else { return }
                guard settingsStore.ttsVoice != newValue else { return }

                appHaptics.light()
                settingsStore.ttsVoice = newValue
            }
        )
    }

    var homePlaybackVoiceSummaryText: String {
        if installedPlaybackVoices.contains(settingsStore.ttsVoice) {
            return settingsStore.ttsVoice.displayName
        }

        if let firstInstalledVoice = installedPlaybackVoices.first {
            return firstInstalledVoice.displayName
        }

        return effectiveTTSVoice.displayName
    }

    /// The symbol shown beside the voice name, or nil to show the Speak voice mark.
    var ttsVoiceReadinessSystemIconName: String? {
        if settingsStore.speakTimeoutTiming.keepsRuntimeWarmIndefinitely,
           isTTSVoiceReadyIndicatorActive {
            return "infinity.circle"
        }

        return nil
    }

    var ttsVoiceReadinessColor: Color {
        return isTTSVoiceReadyIndicatorActive ? Color.yellow : Color.white
    }

    private var isTTSVoiceReadyIndicatorActive: Bool {
        switch ttsManager.state {
        case .preparing, .generating:
            return showsTTSPreparationProgress
        case .idle, .playing, .finished, .error:
            return ttsManager.engine.isPreparedForSynthesis
        }
    }

    var ttsButtonTitle: String {
        if pocketTTSModelManager.isSharedModelReady() == false {
            return String(localized: "Download", comment: "Main button on the Home tab Speak Copied Text card that downloads the KeyVox Speak engine or voice.")
        }

        switch pocketTTSModelManager.installState(for: effectiveTTSVoice) {
        case .notInstalled:
            return String(localized: "Download", comment: "Main button on the Home tab Speak Copied Text card that downloads the KeyVox Speak engine or voice.")
        case .downloading, .installing:
            return String(localized: "Installing", comment: "Main button on the Home tab Speak Copied Text card while the engine or voice is downloading or installing.")
        case .failed:
            return String(localized: "Repair", comment: "Main button on the Home tab Speak Copied Text card that retries a failed install.")
        case .ready:
            if ttsManager.isActive == false && ttsPurchaseController.canStartNewTTSSpeak == false {
                return String(localized: "Unlock", comment: "Main button on the Home tab Speak Copied Text card that opens the purchase for unlimited speaking.")
            }
            return ttsManager.isActive
                ? String(localized: "Stop", comment: "Main button on the Home tab Speak Copied Text card that stops reading aloud.")
                : String(localized: "Speak", comment: "Main button on the Home tab Speak Copied Text card that starts reading the copied text aloud. This is a verb, not the KeyVox Speak brand name.")
        }
    }

    var showsTTSPreparationProgress: Bool {
        TTSPreparationPresentationPolicy.showsProgress(
            state: ttsManager.state,
            progress: ttsManager.preparationProgress,
            visibleThreshold: ttsPreparationVisibleProgressThreshold,
            isWarmStart: ttsManager.isCurrentPlaybackWarmStart
        )
    }

    var showsPrimaryTTSLoadingSpinner: Bool {
        TTSPreparationPresentationPolicy.showsSpinner(
            state: ttsManager.state,
            progress: ttsManager.preparationProgress,
            visibleThreshold: ttsPreparationVisibleProgressThreshold,
            isWarmStart: ttsManager.isCurrentPlaybackWarmStart
        )
    }

    var ttsPreparationProgressLabel: String {
        ttsManager.preparationProgress.formatted(.percent.precision(.fractionLength(0)).rounded(rule: .down))
    }

    var ttsPreparationPercentageText: String? {
        showsTTSPreparationProgress ? ttsPreparationProgressLabel : nil
    }

    var ttsInstallPercentageText: String? {
        guard let activeTTSInstallState else { return nil }

        let progress: Double
        switch activeTTSInstallState {
        case .downloading(let currentProgress), .installing(let currentProgress):
            progress = currentProgress
        case .notInstalled, .ready, .failed:
            return nil
        }

        return progress.formatted(.percent.precision(.fractionLength(0)).rounded(rule: .toNearestOrAwayFromZero))
    }

    var ttsPrimaryStatusPercentageText: String? {
        ttsInstallPercentageText ?? ttsPreparationPercentageText
    }

    var activeTTSInstallState: PocketTTSInstallState? {
        if pocketTTSModelManager.isSharedModelReady() == false {
            switch pocketTTSModelManager.sharedModelInstallState {
            case .downloading, .installing:
                return pocketTTSModelManager.sharedModelInstallState
            case .notInstalled, .failed, .ready:
                break
            }
        }

        let voiceState = pocketTTSModelManager.installState(for: effectiveTTSVoice)
        switch voiceState {
        case .downloading, .installing:
            return voiceState
        case .notInstalled, .failed, .ready:
            return nil
        }
    }

    var showsTTSInstallProgressBar: Bool {
        activeTTSInstallState != nil
    }

    var isTTSPreparationPresentationActive: Bool {
        showsTTSPreparationProgress || showsTTSPreparationSlot || isTTSPreparationVisible
    }

    func syncTTSPreparationPresentation() {
        ttsPreparationRevealToken = UUID()
        showsTTSPreparationSlot = showsTTSPreparationProgress
        isTTSPreparationSlotExpanded = showsTTSPreparationProgress
        isTTSPreparationVisible = showsTTSPreparationProgress
    }

    func updateTTSPreparationPresentation() {
        ttsPreparationRevealToken = UUID()
        ttsPreparationCollapseTask?.cancel()

        if showsTTSPreparationProgress {
            if showsTTSPreparationSlot == false {
                showsTTSPreparationSlot = true
                isTTSPreparationSlotExpanded = false

                DispatchQueue.main.async {
                    guard showsTTSPreparationProgress else { return }

                    withAnimation(.easeInOut(duration: ttsPreparationSlotAnimationDurationSeconds)) {
                        isTTSPreparationSlotExpanded = true
                    }
                }
            }

            if isTTSPreparationVisible == false {
                let revealToken = UUID()
                ttsPreparationRevealToken = revealToken

                DispatchQueue.main.asyncAfter(deadline: .now() + ttsPreparationRevealDelaySeconds) {
                    guard ttsPreparationRevealToken == revealToken else { return }
                    guard showsTTSPreparationProgress else { return }

                    withAnimation(.easeOut(duration: 0.14)) {
                        isTTSPreparationVisible = true
                    }
                }
            }
            return
        }

        guard showsTTSPreparationSlot else { return }

        withAnimation(.easeOut(duration: 0.14)) {
            isTTSPreparationVisible = false
        }

        ttsPreparationCollapseTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: ttsPreparationFadeOutWaitNanoseconds)
            guard Task.isCancelled == false else { return }

            withAnimation(.easeInOut(duration: ttsPreparationSlotAnimationDurationSeconds)) {
                isTTSPreparationSlotExpanded = false
            }

            try? await Task.sleep(
                nanoseconds: UInt64(ttsPreparationSlotAnimationDurationSeconds * 1_000_000_000)
            )
            guard Task.isCancelled == false else { return }
            showsTTSPreparationSlot = false
        }
    }

    var isTTSButtonEnabled: Bool {
        switch pocketTTSModelManager.sharedModelInstallState {
        case .downloading, .installing:
            return false
        case .notInstalled, .failed, .ready:
            break
        }

        switch pocketTTSModelManager.installState(for: effectiveTTSVoice) {
        case .downloading, .installing:
            return false
        case .notInstalled, .failed, .ready:
            return true
        }
    }

    var effectiveTTSVoice: AppSettingsStore.TTSVoice {
        pocketTTSModelManager.effectiveVoice(preferredVoice: settingsStore.ttsVoice)
    }

    func handleKeyVoxSpeakHelpAction() {
        appHaptics.light()
        keyVoxSpeakIntroController.presentHelp(
            hasInstalledSpeakAssets: pocketTTSModelManager.hasInstalledSpeakAssets(
                preferredVoice: settingsStore.ttsVoice
            )
        )
    }

    func handlePrimaryTTSAction() {
        if pocketTTSModelManager.isSharedModelReady() == false {
            switch pocketTTSModelManager.sharedModelInstallState {
            case .notInstalled:
                pendingDownloadConfirmation = .ttsVoiceWithSharedModel(effectiveTTSVoice)
            case .failed:
                pocketTTSModelManager.repairVoiceEnsuringSharedModel(effectiveTTSVoice)
            case .downloading, .installing, .ready:
                break
            }
            return
        }

        switch pocketTTSModelManager.installState(for: effectiveTTSVoice) {
        case .notInstalled:
            pendingDownloadConfirmation = .ttsVoice(effectiveTTSVoice)
        case .failed:
            pocketTTSModelManager.repairVoiceIfNeeded(effectiveTTSVoice)
        case .downloading, .installing:
            break
        case .ready:
            appHaptics.light()
            audioModeCoordinator.handleSpeakClipboardFromApp()
        }
    }

    func handleSecondaryTTSAction() {
        if ttsManager.isPlaybackPaused {
            audioModeCoordinator.handleResumeTTS()
            return
        }

        if ttsManager.state == .playing {
            audioModeCoordinator.handlePauseTTS()
            return
        }

        audioModeCoordinator.handleReplayLastTTS()
    }

    func handleReplayScrub(_ progress: Double) {
        ttsManager.seekReplay(toProgress: progress)
    }

    func handleLiveScrub(_ sampleOffset: Int) {
        ttsManager.seekLivePlayback(toSampleOffset: sampleOffset)
    }
}
