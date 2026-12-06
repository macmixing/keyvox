import AVFoundation
import Foundation

extension TTSPlaybackCoordinator {
    /// The player node's sample clock at the edge of what it has rendered, while playback is
    /// running; nil when nothing is playing.
    var runningPlayerSampleTime: AVAudioFramePosition? {
        guard didStartPlayback, isPaused == false else { return nil }
        if let overrideRunningPlayerSampleTime {
            return overrideRunningPlayerSampleTime
        }
        guard audioEngine.isRunning, playerNode.isPlaying,
              let renderTime = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: renderTime) else {
            return nil
        }
        return playerTime.sampleTime
    }

    var seekHandoverLeadSampleCount: Int {
        TTSSeekTransition.handoverLeadSampleCount(
            sampleRate: playbackFormat.sampleRate,
            renderPeriodSeconds: audioSession.ioBufferDuration
        )
    }

    /// The samples the player node has played since its sample clock last started counting for
    /// the playback position: from its start, or from the latest seek it handed over to.
    func playedSampleCount(atPlayerSampleTime sampleTime: AVAudioFramePosition) -> Int {
        seekHandover?.playedSampleCount(atPlayerSampleTime: sampleTime) ?? max(0, Int(sampleTime))
    }

    /// Hands running playback over to a seek without stopping the player node, and returns the
    /// sample of the audio the hand-over happens at and the audio that was going to play from
    /// there, for the seek to fade out of. The next buffer scheduled takes over from everything
    /// the player node holds.
    ///
    /// Nil when nothing is playing, where a seek restarts the player node instead.
    func beginSeekHandover() -> (sampleOffset: Int, fadingOut: [Float])? {
        guard let playerSampleTime = runningPlayerSampleTime else { return nil }
        let transitionSampleCount = TTSSeekTransition.sampleCount(sampleRate: playbackFormat.sampleRate)
        let handoverSampleTime = TTSSeekHandover.playerSampleTime(
            after: seekHandover,
            currentPlayerSampleTime: playerSampleTime,
            leadSampleCount: seekHandoverLeadSampleCount,
            transitionSampleCount: transitionSampleCount
        )
        let baseSampleOffset = isReplayingCachedAudio ? replayStartSampleOffset : liveSeekBaseSampleOffset
        let handoverSampleOffset = baseSampleOffset + playedSampleCount(atPlayerSampleTime: handoverSampleTime)
        let start = min(max(0, handoverSampleOffset), activePlaybackSamples.count)
        let end = min(start + transitionSampleCount, activePlaybackSamples.count)
        seekHandover = TTSSeekHandover(playerSampleTime: handoverSampleTime)
        return (start, Array(activePlaybackSamples[start..<end]))
    }

    /// Where the next buffer goes on the player node's sample clock after a seek it handed over
    /// to; nil when the player node queues buffers one after another by itself.
    func seekHandoverPlacementForNextBuffer(sampleCount: Int) -> TTSSeekHandover.BufferPlacement? {
        seekHandover?.placeNextBuffer(
            sampleCount: sampleCount,
            currentPlayerSampleTime: runningPlayerSampleTime,
            leadSampleCount: seekHandoverLeadSampleCount
        )
    }

    /// The first samples to schedule from `sampleOffset` after a seek, faded in from
    /// `fadingOut`, and the offset the rest of the audio continues from.
    func seekTransitionSamples(
        from samples: [Float],
        at sampleOffset: Int,
        fadingOut: [Float]
    ) -> (samples: [Float], nextSampleOffset: Int) {
        let end = min(sampleOffset + TTSSeekTransition.sampleCount(sampleRate: playbackFormat.sampleRate), samples.count)
        guard sampleOffset < end else { return ([], sampleOffset) }
        return (
            TTSSeekTransition.crossfade(fadingOut: fadingOut, fadingIn: Array(samples[sampleOffset..<end])),
            end
        )
    }
}
