import Foundation

/// Where live playback stands within the audio its synthesis has generated, in samples, for a
/// bar that seeks while the synthesis is still running.
struct TTSLiveSeekTimeline: Equatable {
    /// Samples played so far.
    let playedSampleCount: Int
    /// Samples the synthesis has generated so far.
    let generatedSampleCount: Int
    /// The furthest sample a seek may reach now.
    let seekableEndSampleCount: Int
    /// The running estimate of the whole playback length until generation finishes, then the
    /// real length.
    let totalSampleCount: Int
    let sampleRate: Double
}
