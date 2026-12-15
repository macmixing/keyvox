import Foundation

extension ParakeetService: DictationSeamRedecoding {
    public var seamRedecodeEngine: DictationTranscriptionEngine? {
        isModelReady ? .parakeet : nil
    }

    /// Decodes the window like a chunk: contiguous audio with the whole pause. Uses only the model
    /// already loaded and never runs beside a transcription.
    public func redecodeSeam(_ audio: [Float], pause: Range<Int>) async -> String? {
        guard let parakeet, !isTranscribing else { return nil }
        let window = DictationSeamWindow.contiguousRange(around: pause, frameCount: audio.count)
        guard let result = try? await parakeet.transcribeWithMetadata(audioFrames: Array(audio[window])) else {
            return nil
        }
        return normalizeWhitespace(result.segments.map(\.text).joined(separator: " "))
    }
}
