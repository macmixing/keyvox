import Testing
@testable import KeyVox_iOS

struct TTSSeekTransitionTests {
    @Test func crossfadeEndsOnTheNewAudioAndStartsCloseToTheOld() {
        let fadingOut = [Float](repeating: 1, count: 4)
        let fadingIn = [Float](repeating: -1, count: 4)

        let samples = TTSSeekTransition.crossfade(fadingOut: fadingOut, fadingIn: fadingIn)

        #expect(samples.count == fadingIn.count)
        #expect(samples.last == fadingIn.last)
        #expect(samples[0] > 0)
        #expect(zip(samples, samples.dropFirst()).allSatisfy { $0 > $1 })
    }

    @Test func withNothingPlayingTheNewAudioFadesInFromSilence() {
        let fadingIn = [Float](repeating: 1, count: 4)

        let samples = TTSSeekTransition.crossfade(fadingOut: [], fadingIn: fadingIn)

        #expect(samples == [0.25, 0.5, 0.75, 1])
    }

    @Test func theTransitionIsTenMilliseconds() {
        #expect(TTSSeekTransition.sampleCount(sampleRate: 24_000) == 240)
    }

    @Test func aFadeOutEndsInSilence() {
        let samples = TTSSeekTransition.fadeOut([Float](repeating: 1, count: 4))

        #expect(samples == [0.75, 0.5, 0.25, 0])
    }

    @Test func aFadeOutHasPlayedOnceTheOutputPlayedItsTail() {
        let renderPeriodSeconds = 1_024.0 / 48_000

        let seconds = TTSSeekTransition.fadeOutPlayedSeconds(
            sampleCountUntilSilence: 1_200,
            sampleRate: 24_000,
            renderPeriodSeconds: renderPeriodSeconds
        )

        #expect(seconds == 1_200.0 / 24_000 + renderPeriodSeconds * TTSSeekTransition.fadeOutTailRenderPeriodCount)
    }

    @Test func theHandoverLeadCoversWholeRenderPeriods() {
        let renderPeriodSeconds = 1_024.0 / 48_000
        let renderPeriodSampleCount = 512

        let lead = TTSSeekTransition.handoverLeadSampleCount(sampleRate: 24_000, renderPeriodSeconds: renderPeriodSeconds)

        #expect(lead == Int(Double(renderPeriodSampleCount) * TTSSeekTransition.handoverLeadRenderPeriodCount))
    }
}
