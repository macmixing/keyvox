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

        do {
            configureAudioGraphIfNeeded()
            // A stop or a newer start that came in while the session was being set up called
            // this playback off. Its turn then leaves the session alone, and a stop during its
            // turn deactivates after it.
            guard try await configureAudioSession(for: sessionID),
                  playbackSessionID == sessionID else { return }
            if audioEngine.isRunning == false {
                try audioEngine.start()
            }
        } catch {
            Self.log("Playback setup failed: \(error.localizedDescription)")
            // A failure of a playback called off meanwhile must not report on what replaced it.
            guard playbackSessionID == sessionID else { return }
            onPlaybackFailed?(error)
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
        liveSeekPaceMeter = TTSLiveSeekPaceMeter()
        liveSeekCurrentLongestWaitSampleCount = 0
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
        // A synthesis that keeps its speed in the background never hands off to background-safe
        // compute, so there is no handoff to wait to see.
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

        let sessionID = playbackSessionID
        do {
            guard try await configureAudioSession(for: sessionID),
                  playbackSessionID == sessionID else { return }
            try await ensureAudioEngineReadyForPlayback(context: "resume")
            // A stop that came in while the engine was being made ready called this resume off.
            guard playbackSessionID == sessionID else { return }
        } catch {
            guard playbackSessionID == sessionID else { return }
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

        do {
            configureAudioGraphIfNeeded()
            // A stop or a newer start that came in while the session was being set up called
            // this replay off. Its turn then leaves the session alone, and a stop during its
            // turn deactivates after it.
            guard try await configureAudioSession(for: sessionID),
                  playbackSessionID == sessionID else { return }
            if audioEngine.isRunning == false {
                try audioEngine.start()
            }
        } catch {
            Self.log("Replay setup failed: \(error.localizedDescription)")
            // A failure of a replay called off meanwhile must not report on what replaced it.
            guard playbackSessionID == sessionID else { return }
            onPlaybackFailed?(error)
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
        liveSeekPaceMeter = TTSLiveSeekPaceMeter()
        liveSeekCurrentLongestWaitSampleCount = 0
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
            if shouldUseAsynchronousAudioSessionActivation {
                await enqueueAudioSessionOperation { [weak self] in
                    await self?.handoffPausedAudioSessionIfNeeded(for: sessionID)
                }.value
            } else {
                await handoffPausedAudioSessionIfNeeded(for: sessionID)
            }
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
        liveSeekPaceMeter = TTSLiveSeekPaceMeter()
        liveSeekCurrentLongestWaitSampleCount = 0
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
                let sessionID = playbackSessionID
                enqueueAudioSessionOperation { [weak self] in
                    await self?.handoffPausedAudioSessionIfNeeded(for: sessionID)
                }
            } else {
                handoffPausedAudioSessionIfNeededSynchronously()
            }
        }
    }

    /// Sets the session up for playback in its turn among the audio session operations. Returns
    /// false, leaving the session alone, when the playback `sessionID` names was called off
    /// before its turn came.
    @discardableResult
    func configureAudioSession(for sessionID: UUID? = nil) async throws -> Bool {
        // Synchronous activation and deactivation finish before they return, so nothing can
        // land out of order.
        guard shouldUseAsynchronousAudioSessionActivation else {
            return try await setUpAudioSession(for: sessionID)
        }
        let outcome = await enqueueAudioSessionOperation { [weak self] () -> Result<Bool, Error> in
            guard let self else { return .success(false) }
            do {
                return .success(try await setUpAudioSession(for: sessionID))
            } catch {
                return .failure(error)
            }
        }.value
        return try outcome.get()
    }

    private func setUpAudioSession(for sessionID: UUID?) async throws -> Bool {
        if let sessionID, playbackSessionID != sessionID {
            return false
        }
        let targetAudioSessionMode = audioSessionMode
        if hasActivatedAudioSession, configuredAudioSessionMode == targetAudioSessionMode {
            return true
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
        return true
    }

    func ensureAudioEngineReadyForPlayback(context: String) async throws {
        configureAudioGraphIfNeeded()
        if audioEngine.isRunning { return }

        Self.log("Audio engine was stopped before playback context=\(context); reconfiguring session and restarting engine.")
        let sessionID = playbackSessionID
        guard try await configureAudioSession(for: sessionID),
              playbackSessionID == sessionID else { return }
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
            enqueueAudioSessionOperation { [weak self] in
                try? await self?.deactivatePlaybackAudioSession(notifyOthers: true)
            }
        } else {
            try? deactivatePlaybackAudioSessionSynchronously(notifyOthers: true)
        }
        hasHandedOffPausedPlaybackSession = false
    }

    func handleFailure(_ error: Error) {
        stop(emitCallback: false)
        onPlaybackFailed?(error)
    }

    /// Hands the paused playback `sessionID` names off to a playback session, unless that
    /// playback was stopped or replaced before the hand-off's turn came.
    private func handoffPausedAudioSessionIfNeeded(for sessionID: UUID) async {
        guard playbackSessionID == sessionID,
              audioSessionMode == .playbackWhilePreservingRecording else { return }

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
