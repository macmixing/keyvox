import SwiftUI

/// The live playback bar fed from playback progress, which redraws as playback and generation
/// move without redrawing the rest of Home.
struct TTSLiveProgressScrubber: View {
    @ObservedObject var playbackProgress: TTSPlaybackProgress
    let onScrub: (Int) -> Void

    var body: some View {
        if let timeline = playbackProgress.liveSeekTimeline {
            TTSLiveScrubber(timeline: timeline, onScrub: onScrub)
        }
    }
}
