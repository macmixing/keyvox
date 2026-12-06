import Foundation

/// How far a seek may move live playback while the synthesis is still delivering audio.
///
/// A seek never leaves less audio ahead of the playhead than playback was allowed to start with,
/// so the start rule's guarantee that audio arrives before playback reaches it still holds after
/// the seek.
enum TTSLiveSeekPolicy {
    /// The audio that has to stay ahead of the playhead: what playback started on, or the longest
    /// wait at the synthesis's current pace once that has grown past it. Playback kept up from the
    /// start lead with the whole request still to generate, so the lead holds for the less that is
    /// left after a seek while the synthesis keeps its pace; a measured slowdown grows it only by
    /// what the slower pace needs.
    static func requiredRunwaySampleCount(
        activeRequiredStartSampleCount: Int,
        activeSilentStartSampleCount: Int,
        currentLongestWaitSampleCount: Int
    ) -> Int {
        max(0, activeRequiredStartSampleCount, activeSilentStartSampleCount, currentLongestWaitSampleCount)
    }

    /// The furthest sample a forward seek may reach: the generated audio less the required runway,
    /// or, once generation is complete, the last generated sample, as for replay.
    static func safeEdgeSampleOffset(
        generatedSampleCount: Int,
        requiredRunwaySampleCount: Int,
        isGenerationComplete: Bool
    ) -> Int {
        guard isGenerationComplete == false else {
            return max(0, generatedSampleCount - 1)
        }
        return max(0, generatedSampleCount - requiredRunwaySampleCount)
    }

    /// The furthest sample a seek may reach from the playhead. A seek back into audio already
    /// generated only grows the buffer ahead, so the playhead itself always stays reachable.
    static func seekableEndSampleOffset(
        safeEdgeSampleOffset: Int,
        playbackSampleOffset: Int,
        generatedSampleCount: Int
    ) -> Int {
        min(max(safeEdgeSampleOffset, playbackSampleOffset), max(0, generatedSampleCount))
    }

    /// The requested sample, kept between the start and the seekable end.
    static func clampedTargetSampleOffset(_ targetSampleOffset: Int, seekableEndSampleOffset: Int) -> Int {
        min(max(0, targetSampleOffset), max(0, seekableEndSampleOffset))
    }
}
