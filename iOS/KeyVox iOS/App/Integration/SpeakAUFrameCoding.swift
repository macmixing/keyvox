import Foundation
import KeyVoxTTS

/// Turns synthesized frames into the property-list values the Speak AU message channel carries,
/// and back.
nonisolated enum SpeakAUFrameCoding {
    private enum Key {
        static let samples = "samples"
        static let frameIndex = "frameIndex"
        static let chunkIndex = "chunkIndex"
        static let chunkCount = "chunkCount"
        static let isChunkFinalBatch = "isChunkFinalBatch"
        static let chunkDebugID = "chunkDebugID"
        static let estimatedRemainingSampleCount = "estimatedRemainingSampleCount"
        static let chunkGeneratedSampleCount = "chunkGeneratedSampleCount"
        static let chunkGenerationDurationSeconds = "chunkGenerationDurationSeconds"
    }

    static func encode(_ frame: KeyVoxTTSAudioFrame) -> [String: Any] {
        var encoded: [String: Any] = [
            Key.samples: frame.samples.withUnsafeBufferPointer { Data(buffer: $0) },
            Key.frameIndex: frame.frameIndex,
            Key.chunkIndex: frame.chunkIndex,
            Key.chunkCount: frame.chunkCount,
            Key.isChunkFinalBatch: frame.isChunkFinalBatch,
            Key.chunkDebugID: frame.chunkDebugID,
            Key.estimatedRemainingSampleCount: frame.estimatedRemainingSampleCount,
        ]
        if let chunkGeneratedSampleCount = frame.chunkGeneratedSampleCount {
            encoded[Key.chunkGeneratedSampleCount] = chunkGeneratedSampleCount
        }
        if let chunkGenerationDurationSeconds = frame.chunkGenerationDurationSeconds {
            encoded[Key.chunkGenerationDurationSeconds] = chunkGenerationDurationSeconds
        }
        return encoded
    }

    /// The extension always synthesizes on the GPU, in the background too.
    static func decode(_ encoded: [String: Any]) -> KeyVoxTTSAudioFrame? {
        guard let samples = encoded[Key.samples] as? Data,
              let frameIndex = encoded[Key.frameIndex] as? Int,
              let chunkIndex = encoded[Key.chunkIndex] as? Int,
              let chunkCount = encoded[Key.chunkCount] as? Int,
              let isChunkFinalBatch = encoded[Key.isChunkFinalBatch] as? Bool,
              let chunkDebugID = encoded[Key.chunkDebugID] as? String,
              let estimatedRemainingSampleCount = encoded[Key.estimatedRemainingSampleCount] as? Int else {
            return nil
        }
        return KeyVoxTTSAudioFrame(
            samples: samples.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) },
            frameIndex: frameIndex,
            chunkIndex: chunkIndex,
            chunkCount: chunkCount,
            computeMode: .foreground,
            isChunkFinalBatch: isChunkFinalBatch,
            chunkDebugID: chunkDebugID,
            estimatedRemainingSampleCount: estimatedRemainingSampleCount,
            chunkGeneratedSampleCount: encoded[Key.chunkGeneratedSampleCount] as? Int,
            chunkGenerationDurationSeconds: encoded[Key.chunkGenerationDurationSeconds] as? Double
        )
    }
}
