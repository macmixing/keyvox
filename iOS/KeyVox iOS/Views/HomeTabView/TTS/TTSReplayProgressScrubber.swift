import SwiftUI

/// The playback bar during replay, fed from playback progress, which redraws as playback moves
/// without redrawing the rest of Home. All of the replay's audio is generated and reachable.
struct TTSReplayProgressScrubber: View {
    @ObservedObject var playbackProgress: TTSPlaybackProgress
    let ttsManager: TTSManager
    /// Seeks to a fraction of the replay.
    let onScrub: (Double) -> Void

    var body: some View {
        let durationSeconds = ttsManager.replayDurationSeconds
        TTSPlaybackScrubber(
            position: .init(
                playedSeconds: playbackProgress.value * durationSeconds,
                generatedSeconds: durationSeconds,
                seekableEndSeconds: durationSeconds,
                totalSeconds: durationSeconds
            ),
            onScrub: { seconds in
                onScrub(durationSeconds > 0 ? seconds / durationSeconds : 0)
            }
        )
    }
}
