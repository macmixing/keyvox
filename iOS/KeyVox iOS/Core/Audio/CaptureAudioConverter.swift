import AVFoundation

/// Converts a capture to a dictation's audio format, one chunk after another. Resampling carries
/// over from each chunk to the next, so one converter follows one capture and is reset between them.
///
/// Not thread safe: the owner calls it from one serial context.
nonisolated final class CaptureAudioConverter {
    private var converter: AVAudioConverter?

    func reset() {
        converter = nil
    }

    /// Returns nil when the chunk cannot be converted or gives no audio.
    func convert(_ inputBuffer: AVAudioPCMBuffer, to outputFormat: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sourceFormat = inputBuffer.format
        if converter == nil || shouldRebuildConverter(for: sourceFormat) {
            converter = AVAudioConverter(from: sourceFormat, to: outputFormat)
        }

        guard let converter else { return nil }

        let outputCapacity = AVAudioFrameCount(
            ceil(Double(inputBuffer.frameLength) * outputFormat.sampleRate / sourceFormat.sampleRate)
        ) + 1
        guard let convertedBuffer = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: outputCapacity) else {
            return nil
        }

        var conversionError: NSError?
        var providedInput = false
        let conversionStatus = converter.convert(to: convertedBuffer, error: &conversionError) { _, outStatus in
            if providedInput {
                outStatus.pointee = .noDataNow
                return nil
            }
            providedInput = true
            outStatus.pointee = .haveData
            return inputBuffer
        }

        guard conversionStatus != .error, convertedBuffer.frameLength > 0 else { return nil }
        return convertedBuffer
    }

    private func shouldRebuildConverter(for inputFormat: AVAudioFormat) -> Bool {
        guard let existingConverter = converter else { return true }

        let existingInput = existingConverter.inputFormat
        if existingInput.sampleRate != inputFormat.sampleRate { return true }
        if existingInput.channelCount != inputFormat.channelCount { return true }
        if existingInput.commonFormat != inputFormat.commonFormat { return true }
        if existingInput.isInterleaved != inputFormat.isInterleaved { return true }
        return false
    }
}
