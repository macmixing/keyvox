import AVFoundation
import Foundation
import KeyVoxTTS

extension TTSPlaybackCoordinator {
    /// Moves replay to a sample of the replayable audio and plays on from there.
    ///
    /// Running replay hands over to the audio at the new sample without stopping the player
    /// node, so the waveform is never cut. Replay that is not running starts over from the sample.
    func seekReplay(toSampleOffset sampleOffset: Int) async {
        guard !replayablePlaybackSamples.isEmpty else { return }
        let safeSampleOffset = min(max(0, sampleOffset), replayablePlaybackSamples.count - 1)
        guard seekRunningReplay(toSampleOffset: safeSampleOffset) == false else { return }
        await replayLastPlayback(startingAtSample: safeSampleOffset, shouldAutoplay: true)
    }

    /// False when replay is not running.
    private func seekRunningReplay(toSampleOffset sampleOffset: Int) -> Bool {
        guard isReplayingCachedAudio, let handover = beginSeekHandover() else { return false }
        Self.log("Seeking running replay samples=\(replayablePlaybackSamples.count) sampleOffset=\(sampleOffset)")

        // The buffers the player node holds no longer count once the seek replaces them.
        scheduledBufferGenerationID = UUID()
        queuedBufferCount = 0
        queuedSampleCount = 0
        totalScheduledSampleCount = 0
        replayStartSampleOffset = sampleOffset
        guard scheduleReplaySamples(from: sampleOffset, fadingOut: handover.fadingOut) else { return true }

        emitPlaybackProgress()
        onPlaybackStarted?()
        return true
    }

    /// Schedules the replayable audio from `sampleOffset` to its end, its first samples faded in
    /// from `fadingOut`. False when a buffer could not be made, which fails playback.
    func scheduleReplaySamples(from sampleOffset: Int, fadingOut: [Float]) -> Bool {
        var startDelay: TimeInterval = 0
        let transition = seekTransitionSamples(from: replayablePlaybackSamples, at: sampleOffset, fadingOut: fadingOut)
        if transition.samples.isEmpty == false {
            guard let buffer = makeBuffer(from: transition.samples) else {
                handleFailure(KeyVoxTTSError.inferenceFailure(String(localized: "PocketTTS replay buffer creation failed.", comment: "Error shown when replaying the last KeyVox Speak audio fails. PocketTTS is a brand name and stays in English.")))
                return false
            }
            scheduleBuffer(buffer, chunkDebugID: "cached-replay", chunkIndex: nil, startDelay: startDelay)
            startDelay += TimeInterval(transition.samples.count) / playbackFormat.sampleRate
        }
        var cursor = transition.nextSampleOffset
        while cursor < replayablePlaybackSamples.count {
            let end = min(cursor + keptSamplesBufferSampleCount, replayablePlaybackSamples.count)
            let slice = Array(replayablePlaybackSamples[cursor..<end])
            guard let buffer = makeBuffer(from: slice) else {
                handleFailure(KeyVoxTTSError.inferenceFailure(String(localized: "PocketTTS replay buffer creation failed.", comment: "Error shown when replaying the last KeyVox Speak audio fails. PocketTTS is a brand name and stays in English.")))
                return false
            }
            scheduleBuffer(
                buffer,
                chunkDebugID: "cached-replay",
                chunkIndex: nil,
                startDelay: startDelay
            )
            startDelay += TimeInterval(slice.count) / playbackFormat.sampleRate
            cursor = end
        }
        return true
    }
}
