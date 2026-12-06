import Combine
import Foundation

enum TTSRuntimeUnloadReason: String {
    case assetInvalidated
    case memoryWarning
    case playbackError
    case playbackFinished
    case playbackPaused
    case prewarmUnused
    case replayableAudioReady
    case settingChangedToImmediate
    case settingChangedToTimed
    case speakTimeoutExpired
    case stopPlayback
}

extension TTSManager {
    func releaseRuntimeWhenReplayableAudioIsReady() {
        guard settingsStore.speakTimeoutTiming == .immediately else {
            Self.log("Retaining PocketTTS runtime until playback ends because speakTimeout=\(settingsStore.speakTimeoutTiming.rawValue).")
            return
        }

        unloadRuntimeImmediately(reason: .replayableAudioReady)
    }

    /// Paused playback whose audio is all generated needs the runtime no more than ended playback
    /// does, so the Speak Timeout runs from the pause, or from the end of the generation when
    /// that comes later. Playback running again calls it off. Until the audio is all generated
    /// the runtime stays, since the request still takes its compute-mode requests through it.
    func scheduleRuntimeUnloadWhilePausedIfNeeded(timing: SpeakTimeoutTiming? = nil) {
        guard isPlaybackPaused, isCurrentRequestReplayReady else { return }
        scheduleRuntimeUnloadAfterPlayback(reason: .playbackPaused, timing: timing)
    }

    /// Calls off the Speak Timeout of a pause once playback runs again. A resume that has only
    /// been asked for leaves it, since a pause can still call that resume off.
    func cancelRuntimeUnloadScheduledWhilePaused() {
        guard pendingRuntimeUnloadReason == .playbackPaused else { return }
        cancelScheduledRuntimeUnload(logContext: "playbackRunningAgain")
    }

    func scheduleRuntimeUnloadAfterPlayback(
        reason: TTSRuntimeUnloadReason,
        startedAt: Date = Date(),
        timing: SpeakTimeoutTiming? = nil
    ) {
        runtimeUnloadTask?.cancel()
        runtimeUnloadTask = nil
        pendingRuntimeUnloadReason = nil
        pendingRuntimeUnloadStartedAt = nil

        let effectiveTiming = timing ?? settingsStore.speakTimeoutTiming
        if effectiveTiming.keepsRuntimeWarmIndefinitely {
            Self.log("Retaining PocketTTS runtime indefinitely reason=\(reason.rawValue).")
            return
        }

        guard let delay = effectiveTiming.unloadDelay else {
            unloadRuntimeImmediately(reason: reason)
            return
        }

        guard engine.isPreparedForSynthesis else {
            Self.log("Skipping PocketTTS runtime unload scheduling reason=\(reason.rawValue) because runtime is not warm.")
            return
        }

        let elapsedTime = max(0, Date().timeIntervalSince(startedAt))
        let remainingDelay = max(0, delay - elapsedTime)
        guard remainingDelay > 0 else {
            unloadRuntimeImmediately(reason: .speakTimeoutExpired)
            return
        }

        pendingRuntimeUnloadReason = reason
        pendingRuntimeUnloadStartedAt = startedAt
        Self.log(
            "Scheduling PocketTTS runtime unload reason=\(reason.rawValue) delaySeconds=\(String(format: "%.0f", remainingDelay))."
        )
        runtimeUnloadTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(remainingDelay * 1_000_000_000))
            guard Task.isCancelled == false else { return }
            self?.unloadRuntimeImmediately(reason: .speakTimeoutExpired)
        }
    }

    func cancelScheduledRuntimeUnload(logContext: String) {
        guard runtimeUnloadTask != nil else { return }

        Self.log("Canceling scheduled PocketTTS runtime unload context=\(logContext).")
        runtimeUnloadTask?.cancel()
        runtimeUnloadTask = nil
        pendingRuntimeUnloadReason = nil
        pendingRuntimeUnloadStartedAt = nil
    }

    func unloadRuntimeImmediately(reason: TTSRuntimeUnloadReason) {
        runtimeUnloadTask?.cancel()
        runtimeUnloadTask = nil
        pendingRuntimeUnloadReason = nil
        pendingRuntimeUnloadStartedAt = nil

        guard engine.isPreparedForSynthesis else {
            Self.log("Skipping PocketTTS runtime unload reason=\(reason.rawValue) because runtime is not warm.")
            return
        }

        Self.log("Unloading PocketTTS runtime reason=\(reason.rawValue).")
        engine.unloadIfNeeded()
        // Whether the runtime is warm is not published, so views showing it redraw from here.
        objectWillChange.send()
    }

    func handleSpeakTimeoutTimingChanged(to timing: SpeakTimeoutTiming) {
        if timing.keepsRuntimeWarmIndefinitely {
            cancelScheduledRuntimeUnload(logContext: "speakTimeoutNever")
            return
        }

        guard let pendingRuntimeUnloadReason else {
            if isPlaybackPaused {
                scheduleRuntimeUnloadWhilePausedIfNeeded(timing: timing)
                return
            }

            if timing == .immediately, isActive == false {
                unloadRuntimeImmediately(reason: .settingChangedToImmediate)
            }

            if timing.unloadDelay != nil,
               isActive == false,
               engine.isPreparedForSynthesis {
                scheduleRuntimeUnloadAfterPlayback(
                    reason: .settingChangedToTimed,
                    timing: timing
                )
            }
            return
        }

        guard timing.unloadDelay != nil else {
            unloadRuntimeImmediately(reason: .settingChangedToImmediate)
            return
        }

        scheduleRuntimeUnloadAfterPlayback(
            reason: pendingRuntimeUnloadReason,
            startedAt: pendingRuntimeUnloadStartedAt ?? Date(),
            timing: timing
        )
    }
}
