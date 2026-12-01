import Foundation

extension TTSManager {
    /// Loads the Speak engine and the selected voice when the app comes to the front, so a Speak
    /// tap skips the cold load. Only the Speak AU extension is held this way: it runs in its own
    /// process, so the app keeps none of its memory. An unused prewarm is released on the Speak
    /// Timeout like a finished playback; the Immediately timeout keeps nothing loaded, so it skips
    /// the prewarm.
    func prewarmRuntimeIfNeeded() {
        guard isActive == false,
              settingsStore.speakTimeoutTiming != .immediately,
              engine.isPreparedForSynthesis == false,
              runtimePrewarmTask == nil else {
            return
        }

        let voiceID = effectiveVoiceProvider().rawValue
        runtimePrewarmTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { runtimePrewarmTask = nil }
            do {
                try await engine.prepareIfNeeded()
                try await engine.prewarmVoiceIfNeeded(voiceID: voiceID)
            } catch {
                Self.log("Skipped the Speak prewarm: \(error.localizedDescription)")
                return
            }
            // A playback that started meanwhile schedules the unload when it ends.
            guard isActive == false else { return }
            guard engine.synthesisKeepsSpeedInBackground else {
                unloadRuntimeImmediately(reason: .prewarmUnused)
                return
            }
            Self.log("Prewarmed the Speak engine and voice \(voiceID).")
            scheduleRuntimeUnloadAfterPlayback(reason: .prewarmUnused)
        }
    }
}
