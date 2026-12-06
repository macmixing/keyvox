import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct TTSPlaybackLoudnessTests {
    private static let windowSampleCount = 100

    @Test func silenceAndMissingAudioReadAsZero() {
        #expect(level(of: [], endingAt: 0) == 0)
        #expect(level(of: [Float](repeating: 0, count: 500), endingAt: 500) == 0)
        #expect(level(of: Self.steady(1, count: 500), endingAt: 0) == 0)
    }

    @Test func aSignalAtTheFullLevelOrAboveReadsAsOne() {
        #expect(isFull(level(of: Self.steady(TTSPlaybackLoudness.fullLevelRMS, count: 500), endingAt: 500)))
        #expect(level(of: Self.steady(1, count: 500), endingAt: 500) == 1)
    }

    @Test func quietSpeechReadsHigherThanItsShareOfTheSignalLevel() {
        let quarter = level(of: Self.steady(TTSPlaybackLoudness.fullLevelRMS / 4, count: 500), endingAt: 500)

        #expect(abs(quarter - 0.5) < 0.001)
    }

    @Test func onlyTheWindowEndingAtThePlaybackPositionIsMeasured() {
        let samples = Self.steady(0, count: 300) + Self.steady(TTSPlaybackLoudness.fullLevelRMS, count: 300)

        #expect(level(of: samples, endingAt: 300) == 0)
        #expect(isFull(level(of: samples, endingAt: 300 + Self.windowSampleCount)))
        let halfway = level(of: samples, endingAt: 300 + Self.windowSampleCount / 2)
        #expect(halfway > 0.1 && halfway < 0.9)
    }

    @Test func aPositionOutsideTheAudioIsBroughtBackInsideIt() {
        let samples = Self.steady(TTSPlaybackLoudness.fullLevelRMS, count: 50)

        #expect(isFull(level(of: samples, endingAt: 10_000)))
        #expect(level(of: samples, endingAt: -5) == 0)
    }

    @Test func nothingPlayingReadsAsZero() {
        let coordinator = TTSPlaybackCoordinator()

        #expect(coordinator.currentPlaybackLoudness == 0)
    }

    private func level(of samples: [Float], endingAt sampleOffset: Int) -> Float {
        TTSPlaybackLoudness.level(
            of: samples,
            endingAt: sampleOffset,
            windowSampleCount: Self.windowSampleCount
        )
    }

    /// Full loudness, allowing for the rounding of the signal level's arithmetic.
    private func isFull(_ level: Float) -> Bool {
        abs(level - 1) < 0.001
    }

    private static func steady(_ value: Float, count: Int) -> [Float] {
        [Float](repeating: value, count: count)
    }
}
