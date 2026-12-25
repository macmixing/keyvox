import AVFoundation

/// Mono Float32 samples as raw bytes, the form the keyboard and the Transcription AU extension
/// hand audio over in.
nonisolated extension AVAudioPCMBuffer {
    /// Returns nil when there are no samples or the sample rate is not one audio can have.
    convenience init?(monoSamples: Data, sampleRate: Double) {
        let frameCount = monoSamples.count / MemoryLayout<Float>.size
        guard frameCount > 0,
              let format = AVAudioFormat(
                  commonFormat: .pcmFormatFloat32,
                  sampleRate: sampleRate,
                  channels: 1,
                  interleaved: false
              ) else {
            return nil
        }
        self.init(pcmFormat: format, frameCapacity: AVAudioFrameCount(frameCount))

        guard let channel = floatChannelData?[0] else { return nil }
        monoSamples.withUnsafeBytes { bytes in
            guard let samples = bytes.bindMemory(to: Float.self).baseAddress else { return }
            channel.update(from: samples, count: frameCount)
        }
        frameLength = AVAudioFrameCount(frameCount)
    }

    var monoSamples: Data {
        guard let channel = floatChannelData?[0] else { return Data() }
        return Data(bytes: channel, count: Int(frameLength) * MemoryLayout<Float>.size)
    }
}
