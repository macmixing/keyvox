import Combine
import Foundation

@MainActor
final class AudioModeCoordinator: ObservableObject {
    /// What asked Speak to start.
    enum SpeakStartOrigin {
        case speakAnywhereAction
        case other
    }

    private let transcriptionManager: TranscriptionManager
    private let ttsManager: TTSManager
    private let appTabRouter: AppTabRouter
    private let ttsPurchaseGate: any TTSPurchaseGating
    private let isSpeakAnywhereSetupShowing: @MainActor () -> Bool
    /// Whether a recording or Speak command is still starting; another command waits for it.
    private(set) var isTransitioning = false
    private var shouldRepairMonitoringAfterTTS = false

    init(
        transcriptionManager: TranscriptionManager,
        ttsManager: TTSManager,
        appTabRouter: AppTabRouter,
        ttsPurchaseGate: any TTSPurchaseGating,
        isSpeakAnywhereSetupShowing: @escaping @MainActor () -> Bool = { false }
    ) {
        self.transcriptionManager = transcriptionManager
        self.ttsManager = ttsManager
        self.appTabRouter = appTabRouter
        self.ttsPurchaseGate = ttsPurchaseGate
        self.isSpeakAnywhereSetupShowing = isSpeakAnywhereSetupShowing
        self.ttsManager.onWillTeardownPlayback = { [weak self] in
            await self?.repairMonitoringAfterTTSIfNeeded()
        }
    }

    func handleStartRecordingCommand(isFromURL: Bool = false) {
        Task { @MainActor in
            guard !isTransitioning else { return }
            isTransitioning = true
            defer { isTransitioning = false }

            Self.log(
                "handleStartRecordingCommand isFromURL=\(String(isFromURL)) transcriptionState=\(String(describing: transcriptionManager.state)) isSessionActive=\(String(transcriptionManager.isSessionActive)) ttsActive=\(String(ttsManager.isActive))"
            )
            KeyVoxIPCBridge.clearRecentTTSPlayback()

            if ttsManager.isActive {
                await ttsManager.stopPlayback()
            }

            _ = await transcriptionManager.performStartRecordingCommand(isFromURL: isFromURL)
        }
    }

    /// Speak brings the person to Home, where its controls are, except when the Speak Anywhere
    /// action starts it while a Speak Anywhere setup is on screen: that setup asked for the run,
    /// so the person stays in it.
    private func showHome(forSpeakStartedBy origin: SpeakStartOrigin) {
        if origin == .speakAnywhereAction, isSpeakAnywhereSetupShowing() {
            return
        }
        appTabRouter.selectedTab = .home
    }

    func handleStartTTSFromPendingRequest(origin: SpeakStartOrigin = .other) {
        Task { @MainActor in
            guard !isTransitioning else { return }
            isTransitioning = true
            defer { isTransitioning = false }

            Self.log(
                "handleStartTTSFromPendingRequest transcriptionState=\(String(describing: transcriptionManager.state)) isSessionActive=\(String(transcriptionManager.isSessionActive))"
            )
            guard ttsPurchaseGate.canStartNewTTSSpeak else {
                ttsPurchaseGate.presentUnlockSheet()
                return
            }
            showHome(forSpeakStartedBy: origin)
            shouldRepairMonitoringAfterTTS = transcriptionManager.isSessionActive
            ttsManager.setPlaybackAudioSessionMode(
                transcriptionManager.isSessionActive
                ? .playbackWhilePreservingRecording
                : .playback
            )

            if transcriptionManager.state != .idle {
                await transcriptionManager.performCancelCurrentUtterance()
            }

            await ttsManager.startPlaybackFromPendingRequest()
        }
    }

    func handleSpeakClipboardFromApp(origin: SpeakStartOrigin = .other) {
        Task { @MainActor in
            guard !isTransitioning else { return }
            isTransitioning = true
            defer { isTransitioning = false }

            Self.log(
                "handleSpeakClipboardFromApp transcriptionState=\(String(describing: transcriptionManager.state)) isSessionActive=\(String(transcriptionManager.isSessionActive)) ttsActive=\(String(ttsManager.isActive))"
            )

            if ttsManager.isActive {
                await ttsManager.stopPlayback()
                return
            }

            guard ttsPurchaseGate.canStartNewTTSSpeak else {
                ttsPurchaseGate.presentUnlockSheet()
                return
            }

            showHome(forSpeakStartedBy: origin)
            shouldRepairMonitoringAfterTTS = transcriptionManager.isSessionActive
            ttsManager.setPlaybackAudioSessionMode(
                transcriptionManager.isSessionActive
                ? .playbackWhilePreservingRecording
                : .playback
            )

            if transcriptionManager.state != .idle {
                await transcriptionManager.performCancelCurrentUtterance()
            }

            await ttsManager.startPlaybackFromClipboard()
        }
    }

    func handleStopTTS() {
        Task { @MainActor in
            await ttsManager.stopPlayback()
        }
    }

    func handlePauseTTS() {
        ttsManager.pausePlayback()
    }

    func handleResumeTTS() {
        ttsManager.resumePlayback()
    }

    func handleReplayLastTTS() {
        Task { @MainActor in
            guard !isTransitioning else { return }
            isTransitioning = true
            defer { isTransitioning = false }

            Self.log(
                "handleReplayLastTTS transcriptionState=\(String(describing: transcriptionManager.state)) isSessionActive=\(String(transcriptionManager.isSessionActive))"
            )
            shouldRepairMonitoringAfterTTS = transcriptionManager.isSessionActive
            ttsManager.setPlaybackAudioSessionMode(
                transcriptionManager.isSessionActive
                ? .playbackWhilePreservingRecording
                : .playback
            )

            if transcriptionManager.state != .idle {
                await transcriptionManager.performCancelCurrentUtterance()
            }

            ttsManager.replayLastPlayback()
        }
    }

    private func repairMonitoringAfterTTSIfNeeded() async {
        guard shouldRepairMonitoringAfterTTS else { return }
        shouldRepairMonitoringAfterTTS = false
        await transcriptionManager.repairMonitoringSessionIfNeeded()
    }

    private static func log(_ message: @autoclosure () -> String) {
        #if DEBUG
        NSLog("[AudioModeCoordinator] %@", message())
        #endif
    }
}
