import AVFoundation
import Foundation

/// Reads any audio file AVFoundation can open and returns it as mono float samples at the
/// requested sample rate, converted with the highest-quality sample rate converter.
enum SpeechAudioReader {
    static func read(_ url: URL, sampleRate: Int) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        guard file.length > 0,
              let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else {
            throw VoiceCreationError("\(url.lastPathComponent) has no audio.")
        }
        try file.read(into: input)

        guard let target = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: Double(sampleRate),
            channels: 1,
            interleaved: false
        ), let converter = AVAudioConverter(from: file.processingFormat, to: target) else {
            throw VoiceCreationError("\(url.lastPathComponent) cannot be converted to \(sampleRate) Hz mono.")
        }
        converter.downmix = true
        converter.sampleRateConverterAlgorithm = AVSampleRateConverterAlgorithm_Mastering
        converter.sampleRateConverterQuality = .max

        let ratio = Double(sampleRate) / file.processingFormat.sampleRate
        let capacity = AVAudioFrameCount((Double(input.frameLength) * ratio).rounded(.up)) + 4_096
        guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else {
            throw VoiceCreationError("Not enough memory to convert \(url.lastPathComponent).")
        }

        var didProvideInput = false
        var conversionError: NSError?
        let status = converter.convert(to: output, error: &conversionError) { _, inputStatus in
            if didProvideInput {
                inputStatus.pointee = .endOfStream
                return nil
            }
            didProvideInput = true
            inputStatus.pointee = .haveData
            return input
        }
        if let conversionError {
            throw conversionError
        }
        guard status != .error, let channel = output.floatChannelData?[0] else {
            throw VoiceCreationError("\(url.lastPathComponent) could not be converted.")
        }
        return Array(UnsafeBufferPointer(start: channel, count: Int(output.frameLength)))
    }
}
