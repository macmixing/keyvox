import AVFoundation
import Foundation

extension TTSPlaybackCoordinator {
    /// Fades running playback out to silence without stopping the player node, so halting it
    /// afterwards cuts nothing audible: a short fade of the audio that plays a lead ahead takes
    /// over from everything the player node holds.
    ///
    /// Returns the sample of the audio the fade begins at, where playback stands from then on,
    /// and how long until the output has played the fade. Nil when nothing is playing.
    func beginFadeOut() -> (sampleOffset: Int, seconds: TimeInterval)? {
        guard isFadingOut == false, let playerSampleTime = runningPlayerSampleTime else { return nil }
        let previousSeekHandover = seekHandover
        guard let handover = beginSeekHandover(),
              let handoverSampleTime = seekHandover?.playerSampleTime,
              handover.fadingOut.isEmpty == false,
              let buffer = makeBuffer(from: TTSSeekTransition.fadeOut(handover.fadingOut)) else {
            // Nothing is left to fade, so the player node is left as it was.
            seekHandover = previousSeekHandover
            return nil
        }

        // The buffers the player node holds no longer count once the fade replaces them.
        scheduledBufferGenerationID = UUID()
        isFadingOut = true
        if isReplayingCachedAudio {
            replayStartSampleOffset = handover.sampleOffset
        } else {
            liveSeekBaseSampleOffset = handover.sampleOffset
        }
        playerNode.scheduleBuffer(
            buffer,
            at: AVAudioTime(sampleTime: handoverSampleTime, atRate: playbackFormat.sampleRate),
            options: .interrupts,
            completionHandler: nil
        )
        let sampleCountUntilSilence = Int(handoverSampleTime - playerSampleTime) + handover.fadingOut.count
        return (
            handover.sampleOffset,
            TTSSeekTransition.fadeOutPlayedSeconds(
                sampleCountUntilSilence: sampleCountUntilSilence,
                sampleRate: playbackFormat.sampleRate,
                renderPeriodSeconds: audioSession.ioBufferDuration
            )
        )
    }

    /// Runs `completion` once a fade-out has played, or as soon as another transport change
    /// needs playback halted first.
    func completeAfterFadeOut(seconds: TimeInterval, _ completion: @escaping () -> Void) {
        pendingFadeOutCompletion = completion
        pendingFadeOutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard Task.isCancelled == false else { return }
            self?.completePendingFadeOut()
        }
    }

    func completePendingFadeOut() {
        guard let completion = pendingFadeOutCompletion else { return }
        pendingFadeOutCompletion = nil
        pendingFadeOutTask?.cancel()
        pendingFadeOutTask = nil
        completion()
    }

    /// Stops playback after fading it out, so the stop never cuts the waveform.
    func stopAfterFadeOut() async {
        if let fadeOut = beginFadeOut() {
            try? await Task.sleep(for: .seconds(fadeOut.seconds))
        }
        stop()
    }
}
