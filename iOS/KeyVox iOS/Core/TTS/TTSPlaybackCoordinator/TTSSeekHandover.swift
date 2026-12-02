import Foundation

/// A seek that running playback handed over to without stopping the player node: at
/// `playerSampleTime` on the node's sample clock the audio at the new spot takes over from what
/// was playing, sample for sample, so the waveform is never cut.
///
/// From the hand-over on every buffer is placed on the node's sample clock, because the node
/// drops buffers queued the ordinary way together with the audio the hand-over replaces.
struct TTSSeekHandover: Equatable {
    /// One buffer's place on the player node's sample clock.
    struct BufferPlacement: Equatable {
        let playerSampleTime: Int64
        /// The buffer takes over from everything the player node held before the seek.
        let takesOver: Bool
    }

    /// The player sample time the audio at the new spot takes over at.
    let playerSampleTime: Int64
    /// The player sample time the next buffer plays at.
    private(set) var nextBufferPlayerSampleTime: Int64

    init(playerSampleTime: Int64) {
        self.playerSampleTime = playerSampleTime
        nextBufferPlayerSampleTime = playerSampleTime
    }

    /// When running playback hands over to a seek: a lead ahead of the player's sample clock, and
    /// never before the transition of the seek before it has played, so what fades out is always
    /// plain audio.
    static func playerSampleTime(
        after previous: TTSSeekHandover?,
        currentPlayerSampleTime: Int64,
        leadSampleCount: Int,
        transitionSampleCount: Int
    ) -> Int64 {
        let leadTime = currentPlayerSampleTime + Int64(leadSampleCount)
        guard let previous else { return leadTime }
        return max(leadTime, previous.playerSampleTime + Int64(transitionSampleCount))
    }

    /// The samples the player node has played of the audio the seek moved to.
    func playedSampleCount(atPlayerSampleTime sampleTime: Int64) -> Int {
        max(0, Int(sampleTime - playerSampleTime))
    }

    /// Places the next buffer straight after the one before it. A buffer whose place the player
    /// has already passed, because the audio ran out before it arrived, plays a lead ahead of the
    /// player's sample clock instead, so none of it is skipped.
    mutating func placeNextBuffer(
        sampleCount: Int,
        currentPlayerSampleTime: Int64?,
        leadSampleCount: Int
    ) -> BufferPlacement {
        let takesOver = nextBufferPlayerSampleTime == playerSampleTime
        var sampleTime = nextBufferPlayerSampleTime
        if let currentPlayerSampleTime, sampleTime < currentPlayerSampleTime {
            sampleTime = currentPlayerSampleTime + Int64(leadSampleCount)
        }
        nextBufferPlayerSampleTime = sampleTime + Int64(sampleCount)
        return BufferPlacement(playerSampleTime: sampleTime, takesOver: takesOver)
    }
}
