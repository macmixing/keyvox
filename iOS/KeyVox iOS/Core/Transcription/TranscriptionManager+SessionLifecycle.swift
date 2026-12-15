import Foundation
import KeyVoxCore

extension TranscriptionManager {
    @discardableResult
    func handleRecorderInterruptedCapture(_ stoppedCapture: StoppedCapture) async -> Bool {
        guard state == .recording else { return false }

        cancelSeamRedecodes()
        cancelUtteranceSafetyWatchdog()
        activeUtteranceID = UUID()
        state = .idle
        isSessionActive = recorder.isMonitoring
        sessionDisablePending = false
        cancelIdleTimeout()
        sessionExpirationDate = nil
        pendingPipelineOutputText = nil
        lastErrorMessage = nil

        let didStageCapture = stageInterruptedCaptureIfNeeded(stoppedCapture)
        keyboardBridge.publishCancelled()
        return didStageCapture
    }

    func armIdleTimeout(timing: SessionDisableTiming? = nil) {
        cancelIdleTimeout()

        guard isSessionActive,
              !sessionDisablePending,
              let idleTimeout = currentIdleTimeout(timing: timing) else {
            return
        }

        let expirationDate = Date().addingTimeInterval(idleTimeout)
        sessionExpirationDate = expirationDate
        idleTimeoutTask = Task { [weak self] in
            let duration = UInt64(idleTimeout * 1_000_000_000)
            do {
                try await Task.sleep(nanoseconds: duration)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            await self?.handleIdleTimeoutFired()
        }
    }

    func cancelIdleTimeout() {
        idleTimeoutTask?.cancel()
        idleTimeoutTask = nil
        sessionExpirationDate = nil
    }

    func armUtteranceSafetyWatchdog(for utteranceID: UUID) {
        cancelUtteranceSafetyWatchdog()

        let configuredThresholds = [
            sessionPolicy.noSpeechAbandonmentTimeout,
            sessionPolicy.postSpeechInactivityTimeout,
            sessionPolicy.emergencyUtteranceCap
        ].compactMap { $0 }
        let minimumThreshold = configuredThresholds.min() ?? 1
        let checkInterval = max(0.05, min(1.0, minimumThreshold / 4))

        utteranceSafetyTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                let sleepDuration = UInt64(checkInterval * 1_000_000_000)
                try? await Task.sleep(nanoseconds: sleepDuration)
                guard await self.shouldCancelUtteranceForSafety(utteranceID: utteranceID) else { continue }
                await self.performCancelCurrentUtterance()
                return
            }
        }
    }

    func cancelUtteranceSafetyWatchdog() {
        utteranceSafetyTask?.cancel()
        utteranceSafetyTask = nil
    }

    func handleIdleTimeoutFired() async {
        guard isSessionActive, !sessionDisablePending, state == .idle else { return }
        await completeSessionShutdown()
    }

    func finishAndDisableSessionIfNeeded() async {
        guard state == .idle else { return }

        if sessionDisablePending {
            await completeSessionShutdown()
            return
        }

        guard isSessionActive else {
            unloadDictationModelIfSessionEnded()
            return
        }

        if shouldDisableSessionImmediatelyWhenIdle() {
            await completeSessionShutdown()
        } else {
            armIdleTimeout()
        }
    }

    func handleSessionDisableTimingChanged(to timing: SessionDisableTiming) async {
        guard isSessionActive, !sessionDisablePending, state == .idle else { return }

        if timing.keepsSessionActiveIndefinitely {
            cancelIdleTimeout()
            return
        }

        if shouldDisableSessionImmediatelyWhenIdle(timing: timing) {
            await completeSessionShutdown()
        } else {
            armIdleTimeout(timing: timing)
        }
    }

    func completeSessionShutdown() async {
        await completeSessionShutdown(publishCancellation: true)
    }

    func releaseSessionMonitoringAfterCapture() async {
        await completeSessionShutdown(publishCancellation: false)
    }

    private func completeSessionShutdown(publishCancellation: Bool) async {
        cancelIdleTimeout()
        cancelUtteranceSafetyWatchdog()

        do {
            try await recorder.stopMonitoring(keepAudioSessionActive: isTTSPlaybackActiveProvider())
            isSessionActive = false
            sessionDisablePending = false
            sessionExpirationDate = nil
            if publishCancellation {
                keyboardBridge.publishCancelled()
            }
            unloadDictationModelIfSessionEnded()
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    /// The dictation model is kept only for a session: once no session is active and nothing is
    /// being transcribed, it is unloaded, and the next dictation loads it again while the user speaks.
    private func unloadDictationModelIfSessionEnded() {
        guard state == .idle, !isSessionActive else { return }
        transcriptionService.unloadModel()
    }

    func performCancelCurrentUtterance() async {
        guard state != .idle else { return }

        let shouldShutdownAfterCancel = sessionDisablePending
        activeUtteranceID = UUID()
        cancelUtteranceSafetyWatchdog()
        pendingPipelineOutputText = nil
        isRecoveringInterruptedCapture = false
        activeInterruptedCaptureRecoveryID = nil
        lastErrorMessage = nil

        cancelSeamRedecodes()
        switch state {
        case .recording:
            recorder.cancelCurrentUtterance()
        case .processingCapture, .transcribing:
            transcriptionService.cancelTranscription()
        case .idle:
            break
        }

        state = .idle
        await releaseStyleRewritePrewarmSession("utterance-cancelled")
        keyboardBridge.publishCancelled()

        if shouldShutdownAfterCancel {
            await completeSessionShutdown()
        } else {
            await finishAndDisableSessionIfNeeded()
        }
    }

    func shouldCancelUtteranceForSafety(utteranceID: UUID) async -> Bool {
        guard activeUtteranceID == utteranceID, state == .recording else { return false }

        let duration = recorder.currentCaptureDuration
        if let emergencyUtteranceCap = sessionPolicy.emergencyUtteranceCap,
           duration >= emergencyUtteranceCap {
            return true
        }

        if !recorder.hasMeaningfulSpeechInCurrentCapture,
           let noSpeechAbandonmentTimeout = sessionPolicy.noSpeechAbandonmentTimeout,
           duration >= noSpeechAbandonmentTimeout {
            return true
        }

        if recorder.hasMeaningfulSpeechInCurrentCapture,
           let inactivity = recorder.timeSinceLastMeaningfulSpeech,
           let postSpeechInactivityTimeout = sessionPolicy.postSpeechInactivityTimeout,
           inactivity >= postSpeechInactivityTimeout {
            return true
        }

        return false
    }
}
