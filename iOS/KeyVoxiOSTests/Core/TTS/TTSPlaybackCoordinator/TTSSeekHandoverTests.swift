import Testing
@testable import KeyVox_iOS

struct TTSSeekHandoverTests {
    private static let lead = 1_024
    private static let transition = 240

    // MARK: - When playback hands over

    @Test func playbackHandsOverALeadAheadOfThePlayerClock() {
        let sampleTime = TTSSeekHandover.playerSampleTime(
            after: nil,
            currentPlayerSampleTime: 48_000,
            leadSampleCount: Self.lead,
            transitionSampleCount: Self.transition
        )

        #expect(sampleTime == 48_000 + Int64(Self.lead))
    }

    @Test func aSeekStraightAfterAnotherWaitsForItsTransition() {
        let first = TTSSeekHandover(playerSampleTime: 48_000 + Int64(Self.lead))

        let sampleTime = TTSSeekHandover.playerSampleTime(
            after: first,
            currentPlayerSampleTime: 48_000,
            leadSampleCount: Self.lead,
            transitionSampleCount: Self.transition
        )

        #expect(sampleTime == first.playerSampleTime + Int64(Self.transition))
    }

    @Test func aLaterSeekHandsOverALeadAheadAgain() {
        let first = TTSSeekHandover(playerSampleTime: 48_000)

        let sampleTime = TTSSeekHandover.playerSampleTime(
            after: first,
            currentPlayerSampleTime: 96_000,
            leadSampleCount: Self.lead,
            transitionSampleCount: Self.transition
        )

        #expect(sampleTime == 96_000 + Int64(Self.lead))
    }

    // MARK: - Where the buffers after it play

    @Test func theFirstBufferTakesOverAndTheRestFollowSampleForSample() {
        var handover = TTSSeekHandover(playerSampleTime: 50_000)
        let bufferSampleCounts = [Self.transition, 12_000, 12_000, 7_531]

        var expectedSampleTime = handover.playerSampleTime
        for (index, sampleCount) in bufferSampleCounts.enumerated() {
            let placement = handover.placeNextBuffer(
                sampleCount: sampleCount,
                currentPlayerSampleTime: 49_000,
                leadSampleCount: Self.lead
            )

            #expect(placement.playerSampleTime == expectedSampleTime)
            #expect(placement.takesOver == (index == 0))
            expectedSampleTime += Int64(sampleCount)
        }
        #expect(handover.nextBufferPlayerSampleTime == expectedSampleTime)
    }

    @Test func buffersKeepTheirPlacesWhilePlaybackIsPaused() {
        var handover = TTSSeekHandover(playerSampleTime: 50_000)
        _ = handover.placeNextBuffer(sampleCount: Self.transition, currentPlayerSampleTime: 49_000, leadSampleCount: Self.lead)

        let placement = handover.placeNextBuffer(sampleCount: 12_000, currentPlayerSampleTime: nil, leadSampleCount: Self.lead)

        #expect(placement.playerSampleTime == 50_000 + Int64(Self.transition))
    }

    @Test func aBufferArrivingAfterTheAudioRanOutPlaysInFull() {
        var handover = TTSSeekHandover(playerSampleTime: 50_000)
        _ = handover.placeNextBuffer(sampleCount: Self.transition, currentPlayerSampleTime: 49_000, leadSampleCount: Self.lead)
        let playerSampleTimePastTheAudio: Int64 = 80_000

        let late = handover.placeNextBuffer(
            sampleCount: 12_000,
            currentPlayerSampleTime: playerSampleTimePastTheAudio,
            leadSampleCount: Self.lead
        )
        let next = handover.placeNextBuffer(
            sampleCount: 12_000,
            currentPlayerSampleTime: playerSampleTimePastTheAudio,
            leadSampleCount: Self.lead
        )

        #expect(late.playerSampleTime == playerSampleTimePastTheAudio + Int64(Self.lead))
        #expect(late.takesOver == false)
        #expect(next.playerSampleTime == late.playerSampleTime + 12_000)
    }

    // MARK: - The playback position

    @Test func thePositionCountsFromTheHandover() {
        let handover = TTSSeekHandover(playerSampleTime: 50_000)

        #expect(handover.playedSampleCount(atPlayerSampleTime: 49_000) == 0)
        #expect(handover.playedSampleCount(atPlayerSampleTime: 50_000) == 0)
        #expect(handover.playedSampleCount(atPlayerSampleTime: 62_000) == 12_000)
    }
}
