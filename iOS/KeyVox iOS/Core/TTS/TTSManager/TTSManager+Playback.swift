import AVFoundation
import Foundation
import KeyVoxTTS
import UIKit

extension TTSManager {
    func startPlaybackFromClipboard() async {
        clearWarningMessage()

        guard let text = clipboardTextProvider()?.trimmingCharacters(in: .whitespacesAndNewlines),
              text.isEmpty == false else {
            showEmptyClipboardWarning()
            return
        }

        let request = KeyVoxTTSRequest(
            id: UUID(),
            text: text,
            createdAt: Date().timeIntervalSince1970,
            sourceSurface: .app,
            voiceID: effectiveVoiceProvider().rawValue,
            kind: .speakClipboardText
        )
        KeyVoxIPCBridge.writeTTSRequest(request)
        await startPlayback(request)
    }

    func startPlaybackFromPendingRequest() async {
        clearWarningMessage()

        guard let request = KeyVoxIPCBridge.readTTSRequest(),
              request.trimmedText.isEmpty == false else {
            resetPreparationState()
            return
        }

        let effectiveVoiceID = effectiveVoiceProvider().rawValue
        let normalizedRequest: KeyVoxTTSRequest
        if request.voiceID == effectiveVoiceID {
            normalizedRequest = request
        } else {
            normalizedRequest = KeyVoxTTSRequest(
                id: request.id,
                text: request.text,
                createdAt: request.createdAt,
                sourceSurface: request.sourceSurface,
                voiceID: effectiveVoiceID,
                kind: request.kind
            )
        }

        await startPlayback(normalizedRequest)
    }

    func startPlayback(_ request: KeyVoxTTSRequest) async {
        clearWarningMessage()
        cancelScheduledRuntimeUnload(logContext: "newPlayback")

        if canReplayExistingAsset(for: request) {
            Self.log(
                "Reusing replayable asset for id=\(request.id.uuidString) voice=\(request.voiceID) source=\(request.sourceSurface.rawValue) textLength=\(request.trimmedText.count)"
            )
            if isActive {
                await stopPlayback()
            }
            replayLastPlayback()
            return
        }

        if isActive {
            await stopPlayback()
        }

        Self.log(
            "Starting request id=\(request.id.uuidString) voice=\(request.voiceID) source=\(request.sourceSurface.rawValue) textLength=\(request.trimmedText.count)"
        )
        activeRequest = request
        hasStartedPlaybackForActiveRequest = false
        didEmitPreparationCompletionForActiveRequest = false
        shouldConsumeFreeSpeakOnPlaybackStart = true
        isPlaybackPaused = false
        lastErrorMessage = nil
        resetPreparationState()
        // A request can start while the app is not in front, where a synthesis that slows in the
        // background has to run its background-safe models from its first step.
        let startsInBackground = applicationStateProvider() != .active
        if startsInBackground == false {
            await engine.prepareForForegroundSynthesis()
        }
        playbackCoordinator.prepareForForegroundPlayback()
        isCurrentPlaybackWarmStart = engine.isPreparedForSynthesis
        Self.log(
            "Playback start runtimeWarm=\(isCurrentPlaybackWarmStart) speakTimeout=\(settingsStore.speakTimeoutTiming.rawValue)"
        )
        updateState(.preparing)

        do {
            try await engine.prepareIfNeeded()
            if startsInBackground {
                // Preparing only loads the models, and the engine takes a compute mode once it
                // is prepared, so this comes before the voice, the first step that runs them.
                requestBackgroundContinuationIfNeeded()
            }
            try await engine.prewarmVoiceIfNeeded(voiceID: request.voiceID)
            updateState(.generating)

            let stream = try await engine.makeAudioStream(
                for: request.trimmedText,
                voiceID: request.voiceID,
                onBackgroundSpeedLost: { [weak self] in
                    self?.handleSynthesisLostBackgroundSpeed() ?? .foreground
                }
            )
            await playbackCoordinator.play(
                stream,
                synthesisKeepsSpeedInBackground: engine.synthesisKeepsSpeedInBackground
            )
        } catch {
            shouldConsumeFreeSpeakOnPlaybackStart = false
            handleError(error.localizedDescription)
        }
    }

    func setPlaybackAudioSessionMode(_ mode: TTSPlaybackCoordinator.AudioSessionMode) {
        playbackCoordinator.setAudioSessionMode(mode)
    }

    func pausePlayback() {
        playbackCoordinator.pause()
    }

    func resumePlayback() {
        clearWarningMessage()
        cancelScheduledRuntimeUnload(logContext: "resumePlayback")

        if playbackCoordinator.canResumePlayback == false,
           let pausedReplaySampleOffset,
           hasReplayablePlayback,
           let lastReplayableRequest {
            activeRequest = lastReplayableRequest
            hasStartedPlaybackForActiveRequest = true
            didEmitPreparationCompletionForActiveRequest = true
            shouldConsumeFreeSpeakOnPlaybackStart = false
            isPlaybackPaused = false
            lastErrorMessage = nil
            resetPreparationState()
            Task { @MainActor [weak self] in
                await self?.playbackCoordinator.replayLastPlayback(startingAtSample: pausedReplaySampleOffset)
            }
            return
        }

        Task { @MainActor [weak self] in
            await self?.playbackCoordinator.resume()
        }
    }

    func replayLastPlayback() {
        guard hasReplayablePlayback else { return }
        clearWarningMessage()

        if let lastReplayableRequest {
            activeRequest = lastReplayableRequest
        }
        hasStartedPlaybackForActiveRequest = false
        didEmitPreparationCompletionForActiveRequest = true
        shouldConsumeFreeSpeakOnPlaybackStart = false
        isPlaybackPaused = false
        pausedReplaySampleOffset = nil
        lastErrorMessage = nil
        resetPreparationState()
        Task { @MainActor [weak self] in
            await self?.playbackCoordinator.replayLastPlayback()
        }
    }

    func seekReplay(toProgress progress: Double) {
        guard hasReplayablePlayback else { return }
        clearWarningMessage()

        let clampedProgress = min(max(0, progress), 1)
        let sampleOffset = Int(Double(playbackCoordinator.replayablePlaybackSampleCount) * clampedProgress)
        let shouldAutoplay = isPlaybackPaused == false

        if let lastReplayableRequest {
            activeRequest = lastReplayableRequest
        }
        hasStartedPlaybackForActiveRequest = true
        didEmitPreparationCompletionForActiveRequest = true
        shouldConsumeFreeSpeakOnPlaybackStart = false
        isReplayingCachedPlayback = true
        playbackProgress = clampedProgress
        if shouldAutoplay {
            pausedReplaySampleOffset = nil
        } else {
            pausedReplaySampleOffset = sampleOffset
            keyboardBridge.publishTTSPaused()
        }
        keyboardBridge.publishTTSPlaybackProgress(playbackProgress)
        lastErrorMessage = nil
        resetPreparationState()
        if shouldAutoplay {
            Task { @MainActor [weak self] in
                await self?.playbackCoordinator.seekReplay(toSampleOffset: sampleOffset)
            }
            return
        }

        if let samples = playbackCoordinator.replayablePlaybackSamplesSnapshot() {
            Self.log("Restoring paused replay position sampleOffset=\(sampleOffset)")
            playbackCoordinator.restorePausedReplay(
                samples: samples,
                pausedSampleOffset: sampleOffset
            )
            refreshSystemPlaybackControls()
            return
        }

        Task { @MainActor [weak self] in
            await self?.playbackCoordinator.replayLastPlayback(
                startingAtSample: sampleOffset,
                shouldAutoplay: false
            )
        }
    }

    func seekLivePlayback(toSampleOffset sampleOffset: Int) {
        guard isLiveSeekAvailable else { return }
        clearWarningMessage()
        playbackCoordinator.seekLivePlayback(toSampleOffset: sampleOffset)
    }

    func stopPlayback() async {
        clearWarningMessage()

        if let activeRequest {
            Self.log("Stop requested for id=\(activeRequest.id.uuidString) voice=\(activeRequest.voiceID)")
        } else {
            Self.log("Stop requested with no active request.")
        }
        playbackCoordinator.stopFadingOut()
        scheduleRuntimeUnloadAfterPlayback(reason: .stopPlayback)
        await onWillTeardownPlayback?()
        KeyVoxIPCBridge.clearTTSRequest()
        keyboardBridge.publishTTSStopped()
        if let lastReplayableRequest {
            persistReplayablePlaybackIfNeeded(for: lastReplayableRequest)
        }
        clearActiveRequest()
    }
}
