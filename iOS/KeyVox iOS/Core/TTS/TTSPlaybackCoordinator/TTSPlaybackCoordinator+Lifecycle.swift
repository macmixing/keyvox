import AVFoundation
import Foundation
import KeyVoxTTS

extension TTSPlaybackCoordinator {
    func restoreReplayablePlayback(samples: [Float]) {
        replayablePlaybackSamples = samples
    }

    func restorePausedReplay(samples: [Float], pausedSampleOffset: Int) {
        let clampedPausedSampleOffset = min(max(0, pausedSampleOffset), max(0, samples.count - 1))

        replayablePlaybackSamples = samples
        activePlaybackSamples = samples
        totalEstimatedPlaybackSampleCount = samples.count
        totalScheduledSampleCount = samples.count
        queuedBufferCount = 0
        queuedSampleCount = 0
        isFinishing = false
        didStartPlayback = true
        isPaused = true
        isReplayingCachedAudio = true
        replayStartSampleOffset = 0
        replayPausedSampleOffset = clampedPausedSampleOffset
        isBackgroundSafeState = false
        hasObservedBackgroundSafeCompute = false
        stopPlaybackProgressTimer()
        emitPlaybackProgress()
    }

    func replayablePlaybackSamplesSnapshot() -> [Float]? {
        guard !replayablePlaybackSamples.isEmpty else { return nil }
        return replayablePlaybackSamples
    }

    func replayPausedSampleOffsetSnapshot() -> Int? {
        guard !replayablePlaybackSamples.isEmpty else { return nil }
        guard replayPausedSampleOffset > 0, replayPausedSampleOffset < replayablePlaybackSamples.count else {
            return nil
        }
        return replayPausedSampleOffset
    }

    func play(
        _ stream: AsyncThrowingStream<KeyVoxTTSAudioFrame, Error>,
        synthesisKeepsSpeedInBackground: Bool = false
    ) async {
        stop(emitCallback: false)
        Self.log(
            "Playback requested. synthesisKeepsSpeedInBackground=\(synthesisKeepsSpeedInBackground)"
        )
        playbackSessionID = UUID()
        let sessionID = playbackSessionID
        latestAudioSessionSetupID = sessionID

        do {
            configureAudioGraphIfNeeded()
            try await configureAudioSession()
            // A stop or a newer start that came in while the session was being set up called
            // this playback off.
            guard playbackSessionID == sessionID else {
                releaseAudioSessionOfCalledOffStart(sessionID)
                return
            }
            if audioEngine.isRunning == false {
                try audioEngine.start()
            }
        } catch {
            Self.log("Playback setup failed: \(error.localizedDescription)")
            // A failure of a playback called off meanwhile must not stop what replaced it.
            guard playbackSessionID == sessionID else { return }
            handleFailure(error)
            return
        }

        queuedBufferCount = 0
        queuedSampleCount = 0
        isFinishing = false
        didStartPlayback = false
        pendingStartBuffers = []
        totalGeneratedSampleCount = 0
        completedSegmentCount = 0
        completedChunkCountBeforeStart = 0
        hasBufferedIntoNextChunk = false
        isBackgroundTransitionArmed = false
        activeRequiredStartSampleCount = 0
        activeSilentStartSampleCount = 0
        synthesisComputeMeter = TTSSynthesisComputeMeter()
        latestComputeRunwaySampleCount = 0
        liveSeekBaseSampleOffset = 0
        isWaitingForResumeBuffer = false
        lastObservedChunkCount = 1
        lastObservedRemainingEstimatedSamples = 0
        totalScheduledSampleCount = 0
        totalEstimatedPlaybackSampleCount = 0
        stopPlaybackProgressTimer()
        isPaused = false
        activePlaybackSamples = []
        isReplayingCachedAudio = false
        replayStartSampleOffset = 0
        replayPausedSampleOffset = 0
        hasHandedOffPausedPlaybackSession = false
        isBackgroundSafeState = false
        // A synthesis that keeps the GPU in the background never hands off to the CPU-only
        // models, so there is no handoff to wait to see.
        hasObservedBackgroundSafeCompute = synthesisKeepsSpeedInBackground
        self.synthesisKeepsSpeedInBackground = synthesisKeepsSpeedInBackground
        notifyBackgroundSafetyChanged()

        playbackTask = Task { [weak self] in
            guard let self else { return }

            do {
                for try await frame in stream {
                    guard Task.isCancelled == false else { return }
                    await MainActor.run {
                        guard self.playbackSessionID == sessionID else { return }
                        self.schedule(frame)
                    }
                }

                guard Task.isCancelled == false else { return }
                await MainActor.run {
                    guard self.playbackSessionID == sessionID else { return }
                    self.isFinishing = true
                    self.replayablePlaybackSamples = self.activePlaybackSamples
                    Self.log("Playback stream finished. queuedBuffers=\(self.queuedBufferCount) queuedSamples=\(self.queuedSampleCount)")
                    // Reported even while paused, so a live bar learns the whole audio can be
                    // reached now.
                    self.emitPlaybackProgress()
                    self.onReplayablePlaybackReady?()
                    self.finishIfPossible()
                }
            } catch {
                await MainActor.run {
                    guard self.playbackSessionID == sessionID else { return }
                    Self.log("Playback stream failed: \(error.localizedDescription)")
                    self.handleFailure(error)
                }
            }
        }
    }

    func stop() {
        stop(emitCallback: true)
    }

    /// Stops playback at once and lets running audio fade out before the player node and the
    /// engine halt, so the stop never cuts the waveform.
    func stopFadingOut() {
        stop(emitCallback: true, fadesOut: true)
    }

    func pause() {
        guard canPausePlayback else { return }
        if isResumeAwaitingFadeOut {
            // The pause before is still fading out, so it stands and its resume is called off.
            isResumeAwaitingFadeOut = false
            return
        }
        // Running playback fades out before it halts, so the pause never cuts the waveform, and
        // resumes from the sample the fade began at.
        let fadeOut = beginFadeOut()
        if isReplayingCachedAudio {
            replayPausedSampleOffset = fadeOut?.sampleOffset ?? currentReplaySampleOffset()
            playbackSessionID = UUID()
            queuedBufferCount = 0
            queuedSampleCount = 0
            isFinishing = false
            totalScheduledSampleCount = 0
        }
        if let fadeOut {
            completeAfterFadeOut(seconds: fadeOut.seconds) { [weak self] in
                guard let self else { return }
                self.haltPlaybackForPause(fadedOutAtSampleOffset: fadeOut.sampleOffset)
                self.emitPlaybackProgress()
                self.notifyBackgroundSafetyChanged()
            }
        } else {
            haltPlaybackForPause(fadedOutAtSampleOffset: nil)
        }
        isPaused = true
        stopPlaybackProgressTimer()
        emitPlaybackProgress()
        Self.log("Playback paused.")
        notifyBackgroundSafetyChanged()
        onPlaybackPaused?()
    }

    func resume() async {
        guard canResumePlayback else { return }
        if let pendingFadeOutTask {
            isResumeAwaitingFadeOut = true
            await pendingFadeOutTask.value
            // A pause or a stop that came in the meantime called this resume off.
            guard isResumeAwaitingFadeOut else { return }
            isResumeAwaitingFadeOut = false
            guard canResumePlayback else { return }
        }
        if isReplayingCachedAudio,
           let pausedReplaySampleOffset = replayPausedSampleOffsetSnapshot() {
            await replayLastPlayback(startingAtSample: pausedReplaySampleOffset, shouldAutoplay: true)
            return
        }
        if shouldDelayResumeUntilBuffered() {
            isWaitingForResumeBuffer = true
            let requiredSamples = deterministicBufferedSampleCount(
                for: lastObservedChunkCount,
                remainingEstimatedSamples: lastObservedRemainingEstimatedSamples
            )
            Self.log(
                "Delaying playback resume for buffer refill. queuedSeconds=\(String(format: "%.3f", bufferedSeconds)) requiredSeconds=\(String(format: "%.3f", Double(requiredSamples) / playbackFormat.sampleRate)) generatedSeconds=\(String(format: "%.3f", Double(totalGeneratedSampleCount) / playbackFormat.sampleRate))"
            )
            resumeIfBufferedEnough()
            return
        }

        do {
            try await configureAudioSession()
            try await ensureAudioEngineReadyForPlayback(context: "resume")
        } catch {
            handleFailure(error)
            return
        }

        playerNode.play()
        isPaused = false
        isWaitingForResumeBuffer = false
        if isReplayingCachedAudio {
            replayPausedSampleOffset = 0
        }
        startPlaybackProgressTimer()
        emitPlaybackProgress()
        Self.log("Playback resumed.")
        notifyBackgroundSafetyChanged()
        onPlaybackResumed?()
    }

    func replayLastPlayback(startingAtSample startSampleOffset: Int = 0, shouldAutoplay: Bool = true) async {
        guard !replayablePlaybackSamples.isEmpty else { return }

        if let pendingFadeOutTask {
            let startID = UUID()
            replayAwaitingFadeOutID = startID
            isResumeAwaitingFadeOut = false
            await pendingFadeOutTask.value
            // A later replay start or a stop that came in the meantime called this one off.
            guard replayAwaitingFadeOutID == startID else { return }
        }
        stop(emitCallback: false, deactivateAudioSession: false)
        let safeStartSampleOffset = min(max(0, startSampleOffset), max(0, replayablePlaybackSamples.count - 1))
        Self.log(
            "Replaying cached playback samples=\(replayablePlaybackSamples.count) startOffset=\(safeStartSampleOffset) autoplay=\(shouldAutoplay)"
        )
        playbackSessionID = UUID()
        let sessionID = playbackSessionID
        latestAudioSessionSetupID = sessionID

        do {
            configureAudioGraphIfNeeded()
            try await configureAudioSession()
            // A stop or a newer start that came in while the session was being set up called
            // this replay off.
            guard playbackSessionID == sessionID else {
                releaseAudioSessionOfCalledOffStart(sessionID)
                return
            }
            if audioEngine.isRunning == false {
                try audioEngine.start()
            }
        } catch {
            Self.log("Replay setup failed: \(error.localizedDescription)")
            // A failure of a replay called off meanwhile must not stop what replaced it.
            guard playbackSessionID == sessionID else { return }
            handleFailure(error)
            return
        }

        queuedBufferCount = 0
        queuedSampleCount = 0
        isFinishing = false
        didStartPlayback = true
        isPaused = !shouldAutoplay
        pendingStartBuffers = []
        completedChunkCountBeforeStart = 0
        hasBufferedIntoNextChunk = false
        isBackgroundTransitionArmed = false
        activeRequiredStartSampleCount = 0
        activeSilentStartSampleCount = 0
        synthesisComputeMeter = TTSSynthesisComputeMeter()
        latestComputeRunwaySampleCount = 0
        liveSeekBaseSampleOffset = 0
        totalScheduledSampleCount = 0
        totalEstimatedPlaybackSampleCount = 0
        stopPlaybackProgressTimer()
        activePlaybackSamples = replayablePlaybackSamples
        totalEstimatedPlaybackSampleCount = replayablePlaybackSamples.count
        isReplayingCachedAudio = true
        replayStartSampleOffset = safeStartSampleOffset
        replayPausedSampleOffset = shouldAutoplay ? 0 : safeStartSampleOffset
        hasHandedOffPausedPlaybackSession = false
        isBackgroundSafeState = false

        guard scheduleReplaySamples(from: safeStartSampleOffset, fadingOut: []) else { return }

        isFinishing = shouldAutoplay
        if shouldAutoplay {
            playerNode.play()
            startPlaybackProgressTimer()
        }
        emitPlaybackProgress()
        if shouldAutoplay {
            onPlaybackStarted?()
        } else {
            onPlaybackPaused?()
            if playerNode.isPlaying {
                playerNode.stop()
            }
            audioEngine.stop()
            await handoffPausedAudioSessionIfNeeded()
            Self.log("Replay prepared in paused state; audio engine stopped while keeping the playback session active.")
        }
    }

    func stop(emitCallback: Bool, deactivateAudioSession: Bool = true, fadesOut: Bool = false) {
        completePendingFadeOut()
        isFadingOut = false
        isResumeAwaitingFadeOut = false
        replayAwaitingFadeOutID = nil
        let fadeOut = fadesOut ? beginFadeOut() : nil
        let hadPlayback = playbackTask != nil || playerNode.isPlaying || queuedBufferCount > 0
        playbackSessionID = UUID()

        playbackTask?.cancel()
        playbackTask = nil
        queuedBufferCount = 0
        queuedSampleCount = 0
        isFinishing = false
        didStartPlayback = false
        pendingStartBuffers.removeAll(keepingCapacity: false)
        totalGeneratedSampleCount = 0
        completedSegmentCount = 0
        completedChunkCountBeforeStart = 0
        hasBufferedIntoNextChunk = false
        isBackgroundTransitionArmed = false
        activeRequiredStartSampleCount = 0
        activeSilentStartSampleCount = 0
        synthesisComputeMeter = TTSSynthesisComputeMeter()
        latestComputeRunwaySampleCount = 0
        liveSeekBaseSampleOffset = 0
        seekHandover = nil
        isWaitingForResumeBuffer = false
        lastObservedChunkCount = 1
        lastObservedRemainingEstimatedSamples = 0
        totalScheduledSampleCount = 0
        totalEstimatedPlaybackSampleCount = 0
        stopPlaybackProgressTimer()
        isPaused = false
        activePlaybackSamples = []
        isReplayingCachedAudio = false
        replayStartSampleOffset = 0
        replayPausedSampleOffset = 0
        isBackgroundSafeState = false
        hasObservedBackgroundSafeCompute = false

        if let fadeOut {
            // Playback is stopped from here on; only the player node and the engine keep going
            // until the output has played the fade.
            completeAfterFadeOut(seconds: fadeOut.seconds) { [weak self] in
                self?.haltPlaybackForStop(deactivateAudioSession: deactivateAudioSession)
            }
        } else {
            haltPlaybackForStop(deactivateAudioSession: deactivateAudioSession)
        }

        if emitCallback, hadPlayback {
            onPlaybackCancelled?()
        }
        notifyBackgroundSafetyChanged()
        emitPlaybackProgress()
    }

    private func haltPlaybackForStop(deactivateAudioSession: Bool) {
        isFadingOut = false
        // A paused player node is not playing but still holds the audio it would resume with,
        // which the next playback would otherwise play first, so it always stops.
        if hasConfiguredAudioGraph {
            playerNode.stop()
        }
        audioEngine.stop()
        if deactivateAudioSession {
            deactivateAudioSessionIfNeeded()
        }
    }

    /// Halts playback for a pause. After a fade-out the player node holds nothing, so live
    /// playback schedules its kept samples again from the sample the fade began at.
    private func haltPlaybackForPause(fadedOutAtSampleOffset sampleOffset: Int?) {
        isFadingOut = false
        if isReplayingCachedAudio {
            if playerNode.isPlaying {
                playerNode.stop()
            }
            seekHandover = nil
            audioEngine.stop()
        } else if let sampleOffset {
            _ = restartStoppedLivePlayback(from: sampleOffset)
        } else {
            playerNode.pause()
            audioEngine.pause()
        }
        if audioSessionMode == .playbackWhilePreservingRecording {
            if shouldUseAsynchronousAudioSessionActivation {
                Task { [weak self] in
                    await self?.handoffPausedAudioSessionIfNeeded()
                }
            } else {
                handoffPausedAudioSessionIfNeededSynchronously()
            }
        }
    }

    func configureAudioSession() async throws {
        let targetAudioSessionMode = audioSessionMode
        // A deactivation from an earlier stop lands after any activation made while it is under
        // way and halts the playback that activation started, so it completes first.
        if let pendingAudioSessionDeactivation {
            await pendingAudioSessionDeactivation.value
        }
        if hasActivatedAudioSession, configuredAudioSessionMode == targetAudioSessionMode {
            return
        }

        if hasActivatedAudioSession {
            try await deactivatePlaybackAudioSession()
        } else if shouldUseAsynchronousAudioSessionActivation, targetAudioSessionMode == .playback {
            try? await deactivatePlaybackAudioSession()
        }

        switch targetAudioSessionMode {
        case .playback:
            hasHandedOffPausedPlaybackSession = false
            try await configurePlaybackAudioSession { audioSession in
                try audioSession.setCategory(
                    .playback,
                    mode: .spokenAudio,
                    policy: .longFormAudio,
                    options: []
                )
                try? audioSession.overrideOutputAudioPort(.none)
            }
        case .playbackWhilePreservingRecording:
            hasHandedOffPausedPlaybackSession = false
            let bluetoothRoutePolicy = AudioBluetoothRoutePolicy(
                preferBuiltInMicrophone: preferBuiltInMicrophoneProvider()
            )
            var categoryOptions: AVAudioSession.CategoryOptions = [.defaultToSpeaker]
            categoryOptions.formUnion(bluetoothRoutePolicy.bluetoothCategoryOptions)
            let resolvedCategoryOptions = categoryOptions
            let routePolicyFamily = bluetoothRoutePolicy.family.rawValue
            try await configurePlaybackAudioSession { audioSession in
                try audioSession.setCategory(
                    .playAndRecord,
                    mode: .default,
                    options: resolvedCategoryOptions
                )
                try audioSession.setAllowHapticsAndSystemSoundsDuringRecording(true)
                Self.log("Configuring preserved playback session routePolicy=\(routePolicyFamily)")
                let isUsingBuiltInReceiver = audioSession.currentOutputPortTypes.contains(.builtInReceiver)
                try? audioSession.overrideOutputAudioPort(isUsingBuiltInReceiver ? .speaker : .none)
            }
        }
        configuredAudioSessionMode = targetAudioSessionMode
        try await activatePlaybackAudioSession()
    }

    func ensureAudioEngineReadyForPlayback(context: String) async throws {
        configureAudioGraphIfNeeded()
        if audioEngine.isRunning { return }

        Self.log("Audio engine was stopped before playback context=\(context); reconfiguring session and restarting engine.")
        try await configureAudioSession()
        try audioEngine.start()
    }

    func finishIfPossible() {
        guard isFinishing, queuedBufferCount == 0, pendingStartBuffers.isEmpty else { return }

        playbackTask = nil
        activePlaybackSamples = []
        isPaused = false
        isReplayingCachedAudio = false
        replayStartSampleOffset = 0
        replayPausedSampleOffset = 0
        isBackgroundSafeState = false
        if playerNode.isPlaying {
            playerNode.stop()
        }
        seekHandover = nil
        audioEngine.stop()
        stopPlaybackProgressTimer()
        emitPlaybackProgress(1)
        deactivateAudioSessionIfNeeded()
        onPlaybackFinished?()
    }

    func deactivateAudioSessionIfNeeded() {
        let shouldDeactivate = audioSessionMode == .playback || hasHandedOffPausedPlaybackSession
        guard shouldDeactivate else {
            Self.log("Preserving active audio session after playback finish.")
            return
        }

        if shouldUseAsynchronousAudioSessionActivation {
            let previousDeactivation = pendingAudioSessionDeactivation
            pendingAudioSessionDeactivation = Task { [weak self] in
                await previousDeactivation?.value
                try? await self?.deactivatePlaybackAudioSession(notifyOthers: true)
            }
        } else {
            try? deactivatePlaybackAudioSessionSynchronously(notifyOthers: true)
        }
        hasHandedOffPausedPlaybackSession = false
    }

    /// A start called off while it set the session up may have activated the session after the
    /// stop that called it off turned it off, so it turns the session off again. A newer start
    /// setting the session up keeps it: a deactivation from here would land on its activation.
    private func releaseAudioSessionOfCalledOffStart(_ setupID: UUID) {
        guard latestAudioSessionSetupID == setupID else { return }
        deactivateAudioSessionIfNeeded()
    }

    func handleFailure(_ error: Error) {
        stop(emitCallback: false)
        onPlaybackFailed?(error)
    }

    private func handoffPausedAudioSessionIfNeeded() async {
        guard audioSessionMode == .playbackWhilePreservingRecording else { return }

        do {
            try await deactivatePlaybackAudioSession()
        } catch {
            Self.log("Failed to deactivate preserved recording session before paused handoff: \(error.localizedDescription)")
        }

        do {
            try await configurePlaybackAudioSession { audioSession in
                try audioSession.setCategory(
                    .playback,
                    mode: .spokenAudio,
                    policy: .longFormAudio,
                    options: []
                )
                try? audioSession.overrideOutputAudioPort(.none)
            }
            configuredAudioSessionMode = .playback
            try await activatePlaybackAudioSession()
            hasHandedOffPausedPlaybackSession = true
            Self.log("Handed paused playback off to playback/spokenAudio session.")
        } catch {
            Self.log("Failed to hand paused playback off to playback session: \(error.localizedDescription)")
        }
    }

    private func handoffPausedAudioSessionIfNeededSynchronously() {
        guard audioSessionMode == .playbackWhilePreservingRecording else { return }

        do {
            try deactivatePlaybackAudioSessionSynchronously()
        } catch {
            Self.log("Failed to deactivate preserved recording session before paused handoff: \(error.localizedDescription)")
        }

        do {
            try audioSession.setCategory(
                .playback,
                mode: .spokenAudio,
                policy: .longFormAudio,
                options: []
            )
            try? audioSession.overrideOutputAudioPort(.none)
            configuredAudioSessionMode = .playback
            try activatePlaybackAudioSessionSynchronously()
            hasHandedOffPausedPlaybackSession = true
            Self.log("Handed paused playback off to playback/spokenAudio session.")
        } catch {
            Self.log("Failed to hand paused playback off to playback session: \(error.localizedDescription)")
        }
    }
}
