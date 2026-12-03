import Foundation

extension TTSManager {
    private enum WarningCopy {
        static let emptyClipboard = String(localized: "Copy something first.", comment: "Warning on the Home tab when KeyVox Speak is started with nothing copied.")
    }

    func showEmptyClipboardWarning() {
        warningMessage = WarningCopy.emptyClipboard
        appHaptics.warning()
    }

    func clearWarningMessage() {
        warningMessage = nil
    }

    func finishPlayback() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let activeRequest {
                Self.log("Playback finished for id=\(activeRequest.id.uuidString) voice=\(activeRequest.voiceID)")
                self.lastReplayableRequest = activeRequest
                self.persistReplayablePlaybackIfNeeded(for: activeRequest)
            } else {
                Self.log("Playback finished with no active request.")
            }
            self.hasReplayablePlayback = self.playbackCoordinator.hasReplayablePlayback
            self.isPlaybackPaused = false
            self.pausedReplaySampleOffset = nil
            self.shouldExposeFinishedSystemPlayback =
                self.hasReplayablePlayback
                && self.playbackCoordinator.audioSessionMode == .playback
            self.updateState(.finished)
            await self.onWillTeardownPlayback?()
            KeyVoxIPCBridge.markRecentTTSPlayback()
            self.scheduleRuntimeUnloadAfterPlayback(reason: .playbackFinished)
            self.clearActiveRequest(
                clearSharedTransportState: false,
                preserveFinishedSystemPlayback: self.hasReplayablePlayback
            )
        }
    }

    func refreshLiveSeekTimeline() {
        let timeline = playbackCoordinator.liveSeekTimeline
        guard playbackProgressModel.liveSeekTimeline != timeline else { return }
        playbackProgressModel.liveSeekTimeline = timeline
    }

    func handleReplayablePlaybackReady() {
        guard let activeRequest else { return }
        lastReplayableRequest = activeRequest
        hasReplayablePlayback = playbackCoordinator.hasReplayablePlayback
        persistReplayablePlaybackIfNeeded(for: activeRequest)
        releaseRuntimeWhenReplayableAudioIsReady()
        scheduleRuntimeUnloadWhilePausedIfNeeded()
        Self.log("Replayable playback became available for id=\(activeRequest.id.uuidString) voice=\(activeRequest.voiceID)")
    }

    func handleError(_ message: String) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let activeRequest {
                Self.log("Playback failed for id=\(activeRequest.id.uuidString) voice=\(activeRequest.voiceID) error=\(message)")
            } else {
                Self.log("Playback failed with no active request. error=\(message)")
            }
            self.warningMessage = nil
            self.lastErrorMessage = message
            self.isPlaybackPaused = false
            self.pausedReplaySampleOffset = nil
            self.scheduleRuntimeUnloadAfterPlayback(reason: .playbackError)
            self.resetPreparationState()
            self.updateState(.error)
            await self.onWillTeardownPlayback?()
            KeyVoxIPCBridge.markRecentTTSPlayback()
            self.keyboardBridge.publishTTSFailed(message: message)
            self.clearActiveRequest(clearPublishedState: false)
        }
    }

    func updateState(_ newState: KeyVoxTTSState) {
        if newState != .finished {
            shouldExposeFinishedSystemPlayback = false
        }
        state = newState
        updateIdleSleepPrevention()

        switch newState {
        case .idle:
            KeyVoxIPCBridge.clearTTSState()
        case .preparing, .generating:
            keyboardBridge.publishTTSPreparing()
        case .playing:
            keyboardBridge.publishTTSPlaying()
        case .finished:
            keyboardBridge.publishTTSFinished()
        case .error:
            keyboardBridge.publishTTSFailed(message: lastErrorMessage)
        }

        refreshSystemPlaybackControls()
    }

    func clearActiveRequest(
        clearPublishedState: Bool = true,
        clearSharedTransportState: Bool = true,
        preserveFinishedSystemPlayback: Bool = false
    ) {
        activeRequest = nil
        hasStartedPlaybackForActiveRequest = false
        didEmitPreparationCompletionForActiveRequest = false
        shouldConsumeFreeSpeakOnPlaybackStart = false
        isCurrentPlaybackWarmStart = false
        hasRequestedBackgroundContinuation = false
        isPlaybackPaused = false
        isReplayingCachedPlayback = false
        pausedReplaySampleOffset = nil
        hasReplayablePlayback = playbackCoordinator.hasReplayablePlayback
        playbackProgress = 0
        if clearSharedTransportState {
            keyboardBridge.publishTTSPlaybackProgress(playbackProgress)
        }
        backgroundSafetyProgress = 0
        isBackgroundSafe = false
        KeyVoxIPCBridge.clearTTSRequest()
        resetPreparationState()
        endBackgroundTaskIfNeeded()

        if clearPublishedState && preserveFinishedSystemPlayback == false {
            state = .idle
            updateIdleSleepPrevention()
            if clearSharedTransportState {
                KeyVoxIPCBridge.clearTTSState()
            }
        }

        if preserveFinishedSystemPlayback {
            state = .finished
            updateIdleSleepPrevention()
        } else if clearPublishedState == false, clearSharedTransportState {
            KeyVoxIPCBridge.clearTTSState()
        }

        if preserveFinishedSystemPlayback == false {
            shouldExposeFinishedSystemPlayback = false
        }

        refreshSystemPlaybackControls()
    }

    func handlePlaybackStarted() {
        if let activeRequest {
            Self.log("Playback started for id=\(activeRequest.id.uuidString) voice=\(activeRequest.voiceID)")
        }
        if shouldConsumeFreeSpeakOnPlaybackStart {
            purchaseGate.consumeFreeTTSSpeakIfNeeded()
            onNewGenerationPlaybackStarted()
            shouldConsumeFreeSpeakOnPlaybackStart = false
        }
        warningMessage = nil
        hasStartedPlaybackForActiveRequest = true
        isPlaybackPaused = false
        cancelRuntimeUnloadScheduledWhilePaused()
        isReplayingCachedPlayback = playbackCoordinator.isReplayingCachedPlayback
        pausedReplaySampleOffset = nil
        hasReplayablePlayback = playbackCoordinator.hasReplayablePlayback
        updateState(.playing)
    }

    func handlePreparationCompleted() {
        preparationProgress = 1
        isPreparationComplete = true
        guard didEmitPreparationCompletionForActiveRequest == false else { return }
        didEmitPreparationCompletionForActiveRequest = true
        appHaptics.success()
    }

    func handlePlaybackPaused() {
        Self.log("Playback paused.")
        isPlaybackPaused = true
        isReplayingCachedPlayback = playbackCoordinator.isReplayingCachedPlayback
        keyboardBridge.publishTTSPaused()
        updateIdleSleepPrevention()
        scheduleRuntimeUnloadWhilePausedIfNeeded()
        if let offset = playbackCoordinator.replayPausedSampleOffsetSnapshot(),
           let request = lastReplayableRequest ?? activeRequest,
           let samples = playbackCoordinator.replayablePlaybackSamplesSnapshot() {
            pausedReplaySampleOffset = offset
            replayCache.updatePauseState(
                request: request,
                sampleCount: samples.count,
                pausedSampleOffset: offset
            )
        }
        refreshSystemPlaybackControls()
    }

    func handlePlaybackResumed() {
        Self.log("Playback resumed.")
        isPlaybackPaused = false
        cancelRuntimeUnloadScheduledWhilePaused()
        isReplayingCachedPlayback = playbackCoordinator.isReplayingCachedPlayback
        pausedReplaySampleOffset = nil
        keyboardBridge.publishTTSResumed()
        updateIdleSleepPrevention()
        if let request = lastReplayableRequest ?? activeRequest,
           let samples = playbackCoordinator.replayablePlaybackSamplesSnapshot() {
            replayCache.updatePauseState(
                request: request,
                sampleCount: samples.count,
                pausedSampleOffset: nil
            )
        }
        refreshSystemPlaybackControls()
    }

    func updatePreparationProgress(
        bufferedSamples: Int,
        requiredSamples: Int,
        hasStartedPlayback: Bool
    ) {
        guard requiredSamples > 0 else { return }

        let normalized = min(1, max(0, Double(bufferedSamples) / Double(requiredSamples)))
        preparationProgress = max(preparationProgress, normalized)
        if hasStartedPlayback && preparationProgress >= 1 {
            isPreparationComplete = true
        }
    }

    func resetPreparationState() {
        preparationProgress = 0
        isPreparationComplete = false
    }

    func handleBackgroundSafetyChanged(progress: Double, isSafe: Bool) {
        // Published only when it moves, since it is reported on every frame and buffer.
        if backgroundSafetyProgress != progress {
            backgroundSafetyProgress = progress
        }

        if isSafe == false {
            isBackgroundSafe = false
            return
        }

        if playbackCoordinator.canContinueBackgroundPlayback {
            guard isBackgroundSafe == false else { return }
            isBackgroundSafe = true
            appHaptics.medium()
            return
        }

        guard hasRequestedBackgroundContinuation == false else { return }
        guard state == .playing, isPlaybackPaused == false, isReplayingCachedPlayback == false else { return }

        requestBackgroundContinuationIfNeeded()
    }

    func restoreReplayablePlaybackIfNeeded() {
        guard let snapshot = replayCache.load() else {
            hasReplayablePlayback = false
            return
        }

        lastReplayableRequest = snapshot.request
        hasReplayablePlayback = true
        if let pausedSampleOffset = snapshot.pausedSampleOffset,
           pausedSampleOffset > 0,
           pausedSampleOffset < snapshot.samples.count {
            playbackCoordinator.restorePausedReplay(
                samples: snapshot.samples,
                pausedSampleOffset: pausedSampleOffset
            )
            pausedReplaySampleOffset = pausedSampleOffset
            activeRequest = snapshot.request
            hasStartedPlaybackForActiveRequest = true
            isPlaybackPaused = true
            isReplayingCachedPlayback = true
            state = .playing
            playbackProgress = playbackCoordinator.currentPlaybackProgress
            keyboardBridge.publishTTSPlaybackProgress(playbackProgress)
            keyboardBridge.publishTTSPaused()
        } else {
            playbackCoordinator.restoreReplayablePlayback(samples: snapshot.samples)
            pausedReplaySampleOffset = nil
        }
        refreshSystemPlaybackControls()
    }

    func persistReplayablePlaybackIfNeeded(for request: KeyVoxTTSRequest) {
        guard let samples = playbackCoordinator.replayablePlaybackSamplesSnapshot() else { return }
        replayCache.save(request: request, samples: samples, pausedSampleOffset: nil)
    }
}
