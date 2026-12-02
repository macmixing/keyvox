import AVFoundation
import Foundation

extension TTSPlaybackCoordinator {
    /// The audio about to be heard while playback is running, for a seek to fade out of; empty
    /// when nothing is playing. Read before the player node stops.
    func audibleSamplesForSeekTransition() -> [Float] {
        guard didStartPlayback, isPaused == false, overrideIsPlayerNodePlaying ?? playerNode.isPlaying else {
            return []
        }
        let count = TTSSeekTransition.sampleCount(sampleRate: playbackFormat.sampleRate)
        let start = min(max(0, currentPlaybackSampleOffset), activePlaybackSamples.count)
        let end = min(start + count, activePlaybackSamples.count)
        return Array(activePlaybackSamples[start..<end])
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
