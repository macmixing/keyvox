import AVFoundation
import Foundation

extension TTSPlaybackCoordinator {
    /// How loud the voice is where playback stands, from 0 to 1; 0 while nothing is audibly
    /// playing. It is worked out, each time it is asked for, from the audio playback already
    /// keeps and the position it already tracks, so reading it adds nothing to the audio
    /// engine and costs nothing while nobody asks.
    var currentPlaybackLoudness: Float {
        guard runningPlayerSampleTime != nil, isFadingOut == false else { return 0 }
        return TTSPlaybackLoudness.level(
            of: isReplayingCachedAudio ? replayablePlaybackSamples : activePlaybackSamples,
            endingAt: currentPlaybackSampleOffset,
            windowSampleCount: Int(playbackFormat.sampleRate * TTSPlaybackLoudness.windowSeconds)
        )
    }
}
