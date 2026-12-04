import Foundation
import KeyVoxTTS

/// One chunk of a simulated synthesis: how much work it is and what each step of it costs.
struct SimulatedSynthesisChunk {
    var prefillStepCount: Int
    var generationStepCount: Int
    var prefillSecondsPerStep: Double
    var secondsPerGenerationStep: Double
    /// A change of generation cost partway through the chunk.
    var slowdown: SimulatedGenerationSlowdown? = nil
}

/// The generation cost a chunk runs at from one of its steps on, the step that ends it included.
struct SimulatedGenerationSlowdown {
    var fromStep: Int
    var secondsPerGenerationStep: Double
}

/// A frame and the compute time, from the start of the synthesis, at which it is delivered.
struct SimulatedSynthesisDelivery {
    let time: Double
    let frame: KeyVoxTTSAudioFrame
}

/// Lays a chunk plan out as the frames the stream generator delivers, batch by batch, each
/// stamped with the compute time its work adds up to.
enum SimulatedSynthesisTimeline {
    static let sampleRate = 24_000.0
    static let samplesPerStep = 1_920
    static let initialBatchStepCount = 4
    static let steadyBatchStepCount = 12
    static let maximumGenerationStepCountBetweenBatches = 13

    static func deliveries(
        for chunks: [SimulatedSynthesisChunk],
        reportsCompute: Bool = true
    ) -> [SimulatedSynthesisDelivery] {
        var deliveries: [SimulatedSynthesisDelivery] = []
        var time = 0.0

        for (chunkIndex, chunk) in chunks.enumerated() {
            let chunkStart = time
            let laterChunks = chunks.dropFirst(chunkIndex + 1)
            let laterEstimatedSampleCount = laterChunks.reduce(0) { $0 + $1.generationStepCount * samplesPerStep }
            let batchStepCount = chunkIndex == 0 ? initialBatchStepCount : steadyBatchStepCount
            time += Double(chunk.prefillStepCount) * chunk.prefillSecondsPerStep
            let prefillDurationSeconds = time - chunkStart
            var emittedStepCount = 0

            func deliver(stepCount: Int, isChunkFinalBatch: Bool) {
                emittedStepCount += stepCount
                let generatedSampleCount = emittedStepCount * samplesPerStep
                let remainingSampleCount = laterEstimatedSampleCount
                    + (isChunkFinalBatch ? 0 : (chunk.generationStepCount - emittedStepCount) * samplesPerStep)
                let compute = KeyVoxTTSChunkCompute(
                    prefillStepCount: chunk.prefillStepCount,
                    prefillDurationSeconds: prefillDurationSeconds,
                    elapsedSeconds: time - chunkStart,
                    generatedSampleCount: generatedSampleCount,
                    largestRemainingPrefillStepCount: laterChunks.map(\.prefillStepCount).max() ?? 0,
                    maximumGenerationSampleCountBetweenBatches: maximumGenerationStepCountBetweenBatches * samplesPerStep,
                    maximumRemainingSampleCount: remainingSampleCount
                )
                deliveries.append(SimulatedSynthesisDelivery(
                    time: time,
                    frame: KeyVoxTTSAudioFrame(
                        samples: [Float](repeating: 0, count: stepCount * samplesPerStep),
                        frameIndex: max(0, emittedStepCount - 1),
                        chunkIndex: chunkIndex,
                        chunkCount: chunks.count,
                        computeMode: .foreground,
                        isChunkFinalBatch: isChunkFinalBatch,
                        chunkDebugID: String(chunkIndex),
                        estimatedRemainingSampleCount: remainingSampleCount,
                        chunkGeneratedSampleCount: isChunkFinalBatch ? generatedSampleCount : nil,
                        chunkGenerationDurationSeconds: isChunkFinalBatch ? time - chunkStart : nil,
                        chunkCompute: reportsCompute ? compute : nil
                    )
                ))
            }

            func secondsPerGenerationStep(at step: Int) -> Double {
                guard let slowdown = chunk.slowdown, step >= slowdown.fromStep else {
                    return chunk.secondsPerGenerationStep
                }
                return slowdown.secondsPerGenerationStep
            }

            var pendingStepCount = 0
            for step in 0..<chunk.generationStepCount {
                time += secondsPerGenerationStep(at: step)
                pendingStepCount += 1
                if pendingStepCount == batchStepCount {
                    deliver(stepCount: pendingStepCount, isChunkFinalBatch: false)
                    pendingStepCount = 0
                }
            }
            // The step that ends the chunk makes no audio.
            time += secondsPerGenerationStep(at: chunk.generationStepCount)
            deliver(stepCount: pendingStepCount, isChunkFinalBatch: true)
        }

        return deliveries
    }
}
