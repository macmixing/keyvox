import SwiftUI

/// The playback bar while the synthesis is still generating, fed from playback progress, which
/// redraws as playback and generation move without redrawing the rest of Home.
struct TTSLiveProgressScrubber: View {
    @ObservedObject var playbackProgress: TTSPlaybackProgress
    /// Seeks to a sample of the audio generated so far.
    let onScrub: (Int) -> Void

    var body: some View {
        if let timeline = playbackProgress.liveSeekTimeline {
            let sampleRate = timeline.sampleRate
            TTSPlaybackScrubber(
                position: .init(
                    playedSeconds: Double(timeline.playedSampleCount) / sampleRate,
                    generatedSeconds: Double(timeline.generatedSampleCount) / sampleRate,
                    seekableEndSeconds: Double(timeline.seekableEndSampleCount) / sampleRate,
                    totalSeconds: Double(timeline.totalSampleCount) / sampleRate
                ),
                onScrub: { seconds in
                    onScrub(min(Int(seconds * sampleRate), timeline.seekableEndSampleCount))
                }
            )
        }
    }
}
