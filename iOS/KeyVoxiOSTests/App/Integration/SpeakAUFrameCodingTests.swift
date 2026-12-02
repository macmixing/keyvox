import KeyVoxTTS
import Testing
@testable import KeyVox_iOS

struct SpeakAUFrameCodingTests {
    @Test func chunkComputeSurvivesTheMessageChannel() throws {
        let compute = KeyVoxTTSChunkCompute(
            prefillStepCount: 42,
            prefillDurationSeconds: 0.25,
            elapsedSeconds: 1.5,
            generatedSampleCount: 23_040,
            largestRemainingPrefillStepCount: 64,
            maximumGenerationSampleCountBetweenBatches: 24_960,
            maximumRemainingSampleCount: 480_000
        )

        let decoded = try #require(SpeakAUFrameCoding.decode(SpeakAUFrameCoding.encode(frame(chunkCompute: compute))))

        #expect(decoded.chunkCompute == compute)
    }

    @Test func framesWithoutChunkComputeDecodeWithoutIt() throws {
        let decoded = try #require(SpeakAUFrameCoding.decode(SpeakAUFrameCoding.encode(frame(chunkCompute: nil))))

        #expect(decoded.chunkCompute == nil)
    }

    private func frame(chunkCompute: KeyVoxTTSChunkCompute?) -> KeyVoxTTSAudioFrame {
        KeyVoxTTSAudioFrame(
            samples: [0, 0.5],
            frameIndex: 3,
            chunkIndex: 1,
            chunkCount: 2,
            computeMode: .foreground,
            isChunkFinalBatch: false,
            chunkDebugID: "",
            estimatedRemainingSampleCount: 1_920,
            chunkCompute: chunkCompute
        )
    }
}
