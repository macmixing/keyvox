import SwiftUI

/// The replay scrubber fed from playback progress, which redraws as playback moves without
/// redrawing the rest of Home.
struct TTSReplayProgressScrubber: View {
    @ObservedObject var playbackProgress: TTSPlaybackProgress
    let ttsManager: TTSManager
    let onScrub: (Double) -> Void

    var body: some View {
        TTSReplayScrubber(
            progress: playbackProgress.value,
            currentTimeSeconds: ttsManager.replayCurrentTimeSeconds,
            durationSeconds: ttsManager.replayDurationSeconds,
            onScrub: onScrub
        )
    }
}
