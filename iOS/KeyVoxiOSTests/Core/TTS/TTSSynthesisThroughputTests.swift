import Foundation
import KeyVoxTTS
import Testing
@testable import KeyVox_iOS

struct TTSSynthesisThroughputTests {
    @Test func inProcessSynthesisNeverCountsOnMeasuredSpeed() {
        var throughput = TTSSynthesisThroughput(profile: .inProcess)
        throughput.record(finishedChunk(audioSeconds: 4, generationSeconds: 1))

        #expect(throughput.dependableRealtimeFactor == nil)
        #expect(throughput.outrunsPlayback == false)
    }

    @Test func backgroundCapableSynthesisCountsOnItsDiscountedMeasuredSpeed() throws {
        let throughput = TTSSynthesisThroughput(profile: backgroundCapable(measuredRealtimeFactor: 4))

        let dependable = try #require(throughput.dependableRealtimeFactor)
        #expect(abs(dependable - 4 * TTSSynthesisThroughput.realtimeFactorSafetyRatio) < 0.0001)
        #expect(throughput.outrunsPlayback)
    }

    @Test func aSlowerRequestLowersTheDependableSpeed() throws {
        var throughput = TTSSynthesisThroughput(profile: backgroundCapable(measuredRealtimeFactor: 4))
        throughput.record(finishedChunk(audioSeconds: 2, generationSeconds: 1))

        let dependable = try #require(throughput.dependableRealtimeFactor)
        #expect(abs(dependable - 2 * TTSSynthesisThroughput.realtimeFactorSafetyRatio) < 0.0001)
    }

    @Test func synthesisBarelyAheadOfPlaybackKeepsTheFullRunway() {
        let speedJustBelowEarlyStart = TTSSynthesisThroughput.minimumRealtimeFactorForEarlyStart
            / TTSSynthesisThroughput.realtimeFactorSafetyRatio * 0.99
        let throughput = TTSSynthesisThroughput(
            profile: backgroundCapable(measuredRealtimeFactor: speedJustBelowEarlyStart)
        )

        #expect(throughput.outrunsPlayback == false)
    }

    @Test func unmeasuredBackgroundCapableSynthesisKeepsTheFullRunway() {
        let throughput = TTSSynthesisThroughput(profile: backgroundCapable(measuredRealtimeFactor: nil))

        #expect(throughput.dependableRealtimeFactor == nil)
        #expect(throughput.outrunsPlayback == false)
    }

    @Test func batchesBeforeAChunkEndsAreNotMeasured() {
        var throughput = TTSSynthesisThroughput(profile: backgroundCapable(measuredRealtimeFactor: nil))
        throughput.record(frame(isChunkFinalBatch: false, generatedSampleCount: 24_000, generationSeconds: 1))

        #expect(throughput.dependableRealtimeFactor == nil)
    }

    private func backgroundCapable(measuredRealtimeFactor: Double?) -> TTSSynthesisProfile {
        TTSSynthesisProfile(keepsSpeedInBackground: true, measuredRealtimeFactor: measuredRealtimeFactor)
    }

    private func finishedChunk(audioSeconds: Double, generationSeconds: Double) -> KeyVoxTTSAudioFrame {
        frame(
            isChunkFinalBatch: true,
            generatedSampleCount: Int(audioSeconds * KeyVoxTTSAudioFrame.sampleRate),
            generationSeconds: generationSeconds
        )
    }

    private func frame(isChunkFinalBatch: Bool, generatedSampleCount: Int, generationSeconds: Double) -> KeyVoxTTSAudioFrame {
        KeyVoxTTSAudioFrame(
            samples: [0],
            frameIndex: 0,
            chunkIndex: 0,
            chunkCount: 2,
            computeMode: .foreground,
            isChunkFinalBatch: isChunkFinalBatch,
            chunkDebugID: "chunk",
            estimatedRemainingSampleCount: 0,
            chunkGeneratedSampleCount: generatedSampleCount,
            chunkGenerationDurationSeconds: generationSeconds
        )
    }
}
