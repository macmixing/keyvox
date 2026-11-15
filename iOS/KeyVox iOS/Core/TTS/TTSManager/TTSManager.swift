import Combine
import AVFoundation
import Foundation
import UIKit

@MainActor
final class TTSManager: ObservableObject {
    enum PlaybackPreparationPhase: Equatable, CaseIterable {
        case preparing
        case readyToReturn
    }

    @Published var state: KeyVoxTTSState = .idle
    @Published var lastErrorMessage: String?
    @Published var warningMessage: String?
    @Published var isPlaybackPreparationViewPresented = false
    @Published var playbackPreparationProgress: Double = 0
    @Published var playbackPreparationPhase: PlaybackPreparationPhase = .preparing
    @Published var isPlaybackPaused = false
    @Published var hasReplayablePlayback = false
    @Published var isReplayingCachedPlayback = false
    @Published var playbackProgress: Double = 0
    @Published var fastModeBackgroundSafetyProgress: Double = 0
    @Published var isFastModeBackgroundSafe = false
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
    var activeRequest: KeyVoxTTSRequest?
    var lastReplayableRequest: KeyVoxTTSRequest?
    var pausedReplaySampleOffset: Int?
    var hasStartedPlaybackForActiveRequest = false
    var didEmitPreparationCompletionForActiveRequest = false
    var shouldConsumeFreeSpeakOnPlaybackStart = false
    var shouldPersistPlaybackPreparationViewUntilBackground = false
    var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    var backgroundTaskReleaseTask: Task<Void, Never>?
    var runtimeUnloadTask: Task<Void, Never>?
    var pendingRuntimeUnloadReason: TTSRuntimeUnloadReason?
    var pendingRuntimeUnloadStartedAt: Date?
    var hasRequestedFastModeBackgroundContinuation = false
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

    var replayCurrentTimeSeconds: Double {
        4
    }

    var replayDurationSeconds: Double {
        9
    }

    var isCurrentRequestReplayReady: Bool {
        guard let activeRequest, let lastReplayableRequest else { return false }
        return hasReplayablePlayback && activeRequest.id == lastReplayableRequest.id
    }

    var currentPlaybackDisplayText: String? {
        return ScreenshotText.pick(en: "KeyVox Speak lets you turn copied text into natural spoken audio, fully on-device, with no accounts, or subscriptions. Try it today!", de: "KeyVox Speak verwandelt kopierten Text in natürlich klingende Sprache, komplett auf dem Gerät, ohne Accounts oder Abos. Probier es noch heute aus!", es: "KeyVox Speak convierte el texto copiado en audio con voz natural, todo en el dispositivo, sin cuentas ni suscripciones. ¡Pruébalo hoy!", fr: "KeyVox Speak transforme le texte copié en audio parlé naturel, entièrement sur l’appareil, sans compte ni abonnement. Essayez-le dès aujourd’hui !")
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

    var isFastModeToggleLocked: Bool {
        guard activeRequest != nil else { return false }
        guard isReplayingCachedPlayback == false else { return false }
        return isCurrentRequestReplayReady == false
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
        onNewGenerationPlaybackStarted: (@MainActor () -> Void)? = nil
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
        self.clipboardTextProvider = { ScreenshotText.pick(en: "KeyVox Speak lets you turn copied text into natural spoken audio, fully on-device, with no accounts, or subscriptions. Try it today!", de: "KeyVox Speak verwandelt kopierten Text in natürlich klingende Sprache, komplett auf dem Gerät, ohne Accounts oder Abos. Probier es noch heute aus!", es: "KeyVox Speak convierte el texto copiado en audio con voz natural, todo en el dispositivo, sin cuentas ni suscripciones. ¡Pruébalo hoy!", fr: "KeyVox Speak transforme le texte copié en audio parlé naturel, entièrement sur l’appareil, sans compte ni abonnement. Essayez-le dès aujourd’hui !") }
        self.effectiveVoiceProvider = effectiveVoiceProvider ?? { settingsStore.ttsVoice }
        self.onNewGenerationPlaybackStarted = onNewGenerationPlaybackStarted ?? {}

        playbackCoordinator.onPlaybackStarted = { [weak self] in
            self?.handlePlaybackStarted()
        }
        if UserDefaults.standard.bool(forKey: "ScreenshotSpeakPlaying") { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.hasReplayablePlayback = true
            self?.isReplayingCachedPlayback = true
            self?.isPlaybackPaused = false
            self?.playbackProgress = 4.0 / 9.0
            self?.state = .playing
        } }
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
            self?.keyboardBridge.publishTTSPlaybackProgress(progress)
            self?.refreshSystemPlaybackControls()
        }
        playbackCoordinator.onPreparationProgress = { [weak self] bufferedSamples, requiredSamples, hasStartedPlayback in
            self?.updatePlaybackPreparationProgress(
                bufferedSamples: bufferedSamples,
                requiredSamples: requiredSamples,
                hasStartedPlayback: hasStartedPlayback
            )
        }
        playbackCoordinator.onFastModeBackgroundSafetyChanged = { [weak self] progress, isSafe in
            self?.handleFastModeBackgroundSafetyChanged(progress: progress, isSafe: isSafe)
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

        restoreReplayablePlaybackIfNeeded()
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

// Throwaway: sample text for App Store screenshots in the app's current language.
enum ScreenshotText {
    static func pick(en: String, de: String, es: String, fr: String) -> String {
        switch Bundle.main.preferredLocalizations.first?.prefix(2) {
        case "de": return de
        case "es": return es
        case "fr":
            guard Bundle.main.preferredLocalizations.first == "fr-CA" else { return fr }
            return fr.replacingOccurrences(of: "[ \u{00A0}\u{202F}]([?!])", with: "$1", options: .regularExpression)
        default: return en
        }
    }
}
