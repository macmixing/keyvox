import Testing
@testable import KeyVox_iOS

struct TTSComputeRunwayPolicyTests {
    private let sampleRate = 24_000.0

    @Test func runwayIsTheLongestWaitWhenChunksComeFasterThanTheyPlay() {
        let costs = TTSSynthesisComputeCosts(
            prefillSecondsPerStep: 0.01,
            generationSecondsPerAudioSecond: 0.5,
            chunkSpeed: 2
        )
        let runway = TTSComputeRunwayPolicy.requiredBufferedSampleCount(
            costs: costs,
            sampleRate: sampleRate,
            largestRemainingPrefillStepCount: 50,
            maximumGenerationSampleCountBetweenBatches: 24_000,
            remainingEstimatedSampleCount: 2_400_000
        )

        #expect(runway == Int(0.01 * 50 * sampleRate) + Int(0.5 * 24_000))
    }

    @Test func runwayAddsTheShortfallWhenChunksComeSlowerThanTheyPlay() {
        let costs = TTSSynthesisComputeCosts(
            prefillSecondsPerStep: 0.01,
            generationSecondsPerAudioSecond: 0.5,
            chunkSpeed: 0.8
        )
        let fasterThanPlayback = TTSSynthesisComputeCosts(
            prefillSecondsPerStep: 0.01,
            generationSecondsPerAudioSecond: 0.5,
            chunkSpeed: 1
        )
        let remainingEstimatedSampleCount = 2_400_000

        func runway(_ costs: TTSSynthesisComputeCosts) -> Int {
            TTSComputeRunwayPolicy.requiredBufferedSampleCount(
                costs: costs,
                sampleRate: sampleRate,
                largestRemainingPrefillStepCount: 50,
                maximumGenerationSampleCountBetweenBatches: 24_000,
                remainingEstimatedSampleCount: remainingEstimatedSampleCount
            )
        }

        #expect(runway(costs) - runway(fasterThanPlayback) == remainingEstimatedSampleCount / 4)
    }

    @Test func runwayDoesNotGrowWithTheTextThatRemainsWhenChunksKeepUp() {
        let costs = TTSSynthesisComputeCosts(
            prefillSecondsPerStep: 0.01,
            generationSecondsPerAudioSecond: 0.5,
            chunkSpeed: 1.2
        )
        let runways = [240_000, 24_000_000].map { remainingEstimatedSampleCount in
            TTSComputeRunwayPolicy.requiredBufferedSampleCount(
                costs: costs,
                sampleRate: sampleRate,
                largestRemainingPrefillStepCount: 50,
                maximumGenerationSampleCountBetweenBatches: 24_000,
                remainingEstimatedSampleCount: remainingEstimatedSampleCount
            )
        }

        #expect(runways[0] == runways[1])
    }
}
