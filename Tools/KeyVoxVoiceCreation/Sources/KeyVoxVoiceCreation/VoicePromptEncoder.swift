@preconcurrency import CoreML
import Foundation
import KeyVoxTTS

/// Runs the voice encoder: the speech of one voice prompt in, the voice prompt the engine
/// conditions on out, in the size the app downloads.
struct VoicePromptEncoder {
    private static let inputName = "audio"
    private static let outputName = "conditioning"

    private let model: MLModel
    let clipSampleCount = PocketTTSModelSource.voicePromptSampleCount
    let promptFrameCount = PocketTTSModelSource.voicePromptFrameCount
    let promptWidth = PocketTTSModelSource.voicePromptFrameWidth

    init(modelURL: URL) throws {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        model = try MLModel(contentsOf: modelURL, configuration: configuration)
    }

    /// Encodes exactly `clipSampleCount` samples into `promptFrameCount * promptWidth` values,
    /// frame after frame.
    func encode(_ clip: [Float]) throws -> [Float] {
        guard clip.count == clipSampleCount else {
            throw VoiceCreationError("The voice encoder needs exactly \(clipSampleCount) samples, not \(clip.count).")
        }
        let input = try MLMultiArray(shape: [1, 1, NSNumber(value: clipSampleCount)], dataType: .float32)
        let inputPointer = input.dataPointer.bindMemory(to: Float.self, capacity: clipSampleCount)
        clip.withUnsafeBufferPointer { source in
            inputPointer.update(from: source.baseAddress!, count: clipSampleCount)
        }

        let output = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: [Self.inputName: input]))
        guard let conditioning = output.featureValue(for: Self.outputName)?.multiArrayValue,
              conditioning.dataType == .float32,
              conditioning.shape.map(\.intValue) == [1, promptFrameCount, promptWidth] else {
            throw VoiceCreationError("The voice encoder did not return a \(promptFrameCount)-frame voice prompt.")
        }

        // Core ML may pad between frames, so read through the array's strides.
        let strides = conditioning.strides.map(\.intValue)
        let frameStride = strides[1]
        let valueStride = strides[2]
        let lastIndex = (promptFrameCount - 1) * frameStride + (promptWidth - 1) * valueStride
        let outputPointer = conditioning.dataPointer.bindMemory(to: Float.self, capacity: lastIndex + 1)
        var prompt = [Float](repeating: 0, count: promptFrameCount * promptWidth)
        for frame in 0..<promptFrameCount {
            for value in 0..<promptWidth {
                prompt[frame * promptWidth + value] = outputPointer[frame * frameStride + value * valueStride]
            }
        }
        return prompt
    }
}
