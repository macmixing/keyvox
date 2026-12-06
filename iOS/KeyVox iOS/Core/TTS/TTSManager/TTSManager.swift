import Combine
import AVFoundation
import Foundation
import UIKit

@MainActor
final class TTSManager: ObservableObject {
    @Published var state: KeyVoxTTSState = .idle
    @Published var lastErrorMessage: String?
    @Published var warningMessage: String?
    /// How much of the buffer playback starts on is ready.
    @Published var preparationProgress: Double = 0
    @Published var isPlaybackPaused = false
    @Published var hasReplayablePlayback = false
    @Published var isReplayingCachedPlayback = false
    /// Playback progress, published on its own so only the views showing it redraw as it moves.
    let playbackProgressModel = TTSPlaybackProgress()
    @Published var backgroundSafetyProgress: Double = 0
    @Published var isBackgroundSafe = false
    @Published var isCurrentPlaybackWarmStart = false

    let settingsStore: AppSettingsStore
    let appHaptics: AppHapticsEmitting
    let keyboardBridge: KeyVoxKeyboardBridge
    let engine: any TTSEngine
    let playbackCoordinator: TTSPlaybackCoordinator
    let purchaseGate: any TTSPurchaseGating
    let replayCache: TTSReplayCache
    let systemPlaybackController: TTSSystemPlaybackController?
    let forceRegenerationForMatchingTranscript: Bool
    let clipboardTextProvider: @MainActor () -> String?
    let effectiveVoiceProvider: @MainActor () -> AppSettingsStore.TTSVoice
    let onNewGenerationPlaybackStarted: @MainActor () -> Void
    let applicationStateProvider: @MainActor () -> UIApplication.State
    var activeRequest: KeyVoxTTSRequest?
    var lastReplayableRequest: KeyVoxTTSRequest?
    var pausedReplaySampleOffset: Int?
    var hasStartedPlaybackForActiveRequest = false
    var didEmitPreparationCompletionForActiveRequest = false
    /// The buffer playback starts on is ready; reset with the preparation progress.
    var isPreparationComplete = false
    var shouldConsumeFreeSpeakOnPlaybackStart = false
    var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    var backgroundTaskReleaseTask: Task<Void, Never>?
    var runtimeUnloadTask: Task<Void, Never>?
    var runtimePrewarmTask: Task<Void, Never>?
    var pendingRuntimeUnloadReason: TTSRuntimeUnloadReason?
    var pendingRuntimeUnloadStartedAt: Date?
    var hasRequestedBackgroundContinuation = false
    var isProtectedDataLockTransitionActive = false
    var shouldExposeFinishedSystemPlayback = false
    var lastSystemPlaybackClearReason: String?
    var onWillTeardownPlayback: (() async -> Void)?
    var cancellables = Set<AnyCancellable>()

    var shouldPreventIdleSleep: Bool {
        TTSManagerPolicy.shouldPreventIdleSleep(for: state, isPlaybackPaused: isPlaybackPaused)
    }

    var isActive: Bool {
        TTSManagerPolicy.isActive(state)
    }

    var playbackProgress: Double {
        get { playbackProgressModel.value }
        set { playbackProgressModel.value = newValue }
    }

    var replayCurrentTimeSeconds: Double {
        ScreenshotCapture.playbackTranscript != nil ? ScreenshotCapture.playbackElapsed : playbackCoordinator.currentPlaybackSeconds
    }

    var replayDurationSeconds: Double {
        ScreenshotCapture.playbackTranscript != nil ? ScreenshotCapture.playbackDuration : playbackCoordinator.totalPlaybackSeconds
    }

    /// Live playback of the current request can seek within the audio generated so far.
    var isLiveSeekAvailable: Bool {
        state == .playing
            && isReplayingCachedPlayback == false
            && playbackCoordinator.supportsLiveSeek
    }

    var isCurrentRequestReplayReady: Bool {
        guard let activeRequest, let lastReplayableRequest else { return false }
        return hasReplayablePlayback && activeRequest.id == lastReplayableRequest.id
    }

    /// A Speak is under way and the check mark on its transport button, which says it can keep
    /// going with KeyVox in the background, has not appeared yet.
    var isWaitingForBackgroundSafeCheckmark: Bool {
        guard isActive, isReplayingCachedPlayback == false else { return false }
        let showsBackgroundSafeCheckmark = state == .playing && isBackgroundSafe
        return showsBackgroundSafeCheckmark == false && isCurrentRequestReplayReady == false
    }

    var currentPlaybackDisplayText: String? {
        if let transcript = ScreenshotCapture.playbackTranscript { return transcript }
        if let activeRequest, activeRequest.trimmedText.isEmpty == false {
            return activeRequest.trimmedText
        }
        if hasReplayablePlayback,
           let lastReplayableRequest,
           lastReplayableRequest.trimmedText.isEmpty == false {
            return lastReplayableRequest.trimmedText
        }
        return nil
    }

    func canReplayExistingAsset(for request: KeyVoxTTSRequest) -> Bool {
        guard forceRegenerationForMatchingTranscript == false else {
            return false
        }

        guard hasReplayablePlayback,
              let lastReplayableRequest else {
            return false
        }

        return lastReplayableRequest.kind == request.kind
            && lastReplayableRequest.voiceID == request.voiceID
            && lastReplayableRequest.trimmedText == request.trimmedText
    }

    init(
        settingsStore: AppSettingsStore,
        appHaptics: AppHapticsEmitting,
        keyboardBridge: KeyVoxKeyboardBridge,
        engine: any TTSEngine,
        playbackCoordinator: TTSPlaybackCoordinator,
        purchaseGate: any TTSPurchaseGating,
        systemPlaybackController: TTSSystemPlaybackController? = nil,
        forceRegenerationForMatchingTranscript: Bool = false,
        replayCache: TTSReplayCache? = nil,
        clipboardTextProvider: (@MainActor () -> String?)? = nil,
        effectiveVoiceProvider: (@MainActor () -> AppSettingsStore.TTSVoice)? = nil,
        onNewGenerationPlaybackStarted: (@MainActor () -> Void)? = nil,
        applicationStateProvider: (@MainActor () -> UIApplication.State)? = nil
    ) {
        self.settingsStore = settingsStore
        self.appHaptics = appHaptics
        self.keyboardBridge = keyboardBridge
        self.engine = engine
        self.playbackCoordinator = playbackCoordinator
        self.purchaseGate = purchaseGate
        self.systemPlaybackController = systemPlaybackController
        self.forceRegenerationForMatchingTranscript = forceRegenerationForMatchingTranscript
        self.replayCache = replayCache ?? TTSReplayCache()
        self.clipboardTextProvider = clipboardTextProvider ?? { UIPasteboard.general.string }
        self.effectiveVoiceProvider = effectiveVoiceProvider ?? { settingsStore.ttsVoice }
        self.onNewGenerationPlaybackStarted = onNewGenerationPlaybackStarted ?? {}
        self.applicationStateProvider = applicationStateProvider ?? { UIApplication.shared.applicationState }

        playbackCoordinator.onPlaybackStarted = { [weak self] in
            self?.handlePlaybackStarted()
        }
        playbackCoordinator.onPreparationCompleted = { [weak self] in
            self?.handlePreparationCompleted()
        }
        playbackCoordinator.onPlaybackPaused = { [weak self] in
            self?.handlePlaybackPaused()
        }
        playbackCoordinator.onPlaybackResumed = { [weak self] in
            self?.handlePlaybackResumed()
        }
        playbackCoordinator.onPlaybackFinished = { [weak self] in
            self?.finishPlayback()
        }
        playbackCoordinator.onPlaybackCancelled = { [weak self] in
            if let self {
                Self.log(
                    "Playback cancelled callback state=\(self.state.rawValue) paused=\(self.isPlaybackPaused) replaying=\(self.isReplayingCachedPlayback) pausedOffset=\(self.pausedReplaySampleOffset.map(String.init) ?? "nil") hasReplayable=\(self.hasReplayablePlayback)"
                )
            }
            self?.clearActiveRequest()
        }
        playbackCoordinator.onPlaybackFailed = { [weak self] error in
            self?.handleError(error.localizedDescription)
        }
        playbackCoordinator.onPlaybackProgressChanged = { [weak self] progress in
            self?.playbackProgress = progress
            self?.refreshLiveSeekTimeline()
            self?.keyboardBridge.publishTTSPlaybackProgress(progress)
            self?.refreshSystemPlaybackControls()
        }
        playbackCoordinator.onPreparationProgress = { [weak self] bufferedSamples, requiredSamples, hasStartedPlayback in
            self?.updatePreparationProgress(
                bufferedSamples: bufferedSamples,
                requiredSamples: requiredSamples,
                hasStartedPlayback: hasStartedPlayback
            )
        }
        playbackCoordinator.onBackgroundSafetyChanged = { [weak self] progress, isSafe in
            self?.handleBackgroundSafetyChanged(progress: progress, isSafe: isSafe)
        }
        playbackCoordinator.onReplayablePlaybackReady = { [weak self] in
            self?.handleReplayablePlaybackReady()
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAudioSessionInterruptionNotification(_:)),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAudioSessionRouteChangeNotification(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleProtectedDataWillBecomeUnavailableNotification(_:)),
            name: UIApplication.protectedDataWillBecomeUnavailableNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleProtectedDataDidBecomeAvailableNotification(_:)),
            name: UIApplication.protectedDataDidBecomeAvailableNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMemoryWarningNotification(_:)),
            name: UIApplication.didReceiveMemoryWarningNotification,
            object: nil
        )

        settingsStore.$speakTimeoutTiming
            .dropFirst()
            .sink { [weak self] timing in
                self?.handleSpeakTimeoutTimingChanged(to: timing)
            }
            .store(in: &cancellables)

        if ScreenshotCapture.playbackTranscript != nil {
            hasReplayablePlayback = true
            isReplayingCachedPlayback = true
            playbackProgress = ScreenshotCapture.playbackElapsed / ScreenshotCapture.playbackDuration
            state = .playing
        } else if !ScreenshotCapture.home {
            restoreReplayablePlaybackIfNeeded()
        }
        configureSystemPlaybackController()
        updateIdleSleepPrevention()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    static func log(_ message: String) {
        #if DEBUG
        NSLog("[TTSManager] %@", message)
        #endif
    }
}
