@preconcurrency import CoreML
import Foundation
import KeyVoxTTS

/// Runs the voice encoder: the speech of a voice's source in, the voice prompt the engine
/// conditions on out, one frame for every 80 ms of speech.
struct VoicePromptEncoder {
    private static let inputName = "audio"
    private static let outputName = "conditioning"

    static let frameSampleCount = PocketTTSModelSource.voicePromptFrameSampleCount
    static let maxFrameCount = PocketTTSModelSource.maxVoicePromptFrameCount
    static let frameWidth = PocketTTSModelSource.voicePromptFrameWidth

    private let model: MLModel

    init(modelURL: URL) throws {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        model = try MLModel(contentsOf: modelURL, configuration: configuration)
    }

    /// Pads the speech with silence to a whole number of frames and encodes it into
    /// `frames * frameWidth` values, frame after frame.
    func encode(_ speech: [Float]) throws -> (prompt: [Float], frameCount: Int) {
        let frameCount = (speech.count + Self.frameSampleCount - 1) / Self.frameSampleCount
        guard frameCount > 0 else {
            throw VoiceCreationError("The source has no audio.")
        }
        guard frameCount <= Self.maxFrameCount else {
            throw VoiceCreationError(String(
                format: "The source is %.2f s long. A voice can be made from at most %.2f s of speech.",
                Double(speech.count) / Double(PocketTTSModelSource.audioSampleRate),
                Double(Self.maxFrameCount * Self.frameSampleCount) / Double(PocketTTSModelSource.audioSampleRate)
            ))
        }
        let sampleCount = frameCount * Self.frameSampleCount
        let input = try MLMultiArray(shape: [1, 1, NSNumber(value: sampleCount)], dataType: .float32)
        let inputPointer = input.dataPointer.bindMemory(to: Float.self, capacity: sampleCount)
        inputPointer.update(repeating: 0, count: sampleCount)
        speech.withUnsafeBufferPointer { source in
            inputPointer.update(from: source.baseAddress!, count: speech.count)
        }

        let output = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: [Self.inputName: input]))
        guard let conditioning = output.featureValue(for: Self.outputName)?.multiArrayValue,
              conditioning.dataType == .float32,
              conditioning.shape.map(\.intValue) == [1, frameCount, Self.frameWidth] else {
            throw VoiceCreationError("The voice encoder did not return a \(frameCount)-frame voice prompt.")
        }

        // Core ML may pad between frames, so read through the array's strides.
        let strides = conditioning.strides.map(\.intValue)
        let frameStride = strides[1]
        let valueStride = strides[2]
        let lastIndex = (frameCount - 1) * frameStride + (Self.frameWidth - 1) * valueStride
        let outputPointer = conditioning.dataPointer.bindMemory(to: Float.self, capacity: lastIndex + 1)
        var prompt = [Float](repeating: 0, count: frameCount * Self.frameWidth)
        for frame in 0..<frameCount {
            for value in 0..<Self.frameWidth {
                prompt[frame * Self.frameWidth + value] = outputPointer[frame * frameStride + value * valueStride]
            }
        }
        return (prompt, frameCount)
    }
}
