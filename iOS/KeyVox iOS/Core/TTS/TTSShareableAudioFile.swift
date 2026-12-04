import AVFoundation
import Foundation

/// Makes the file a saved Speak is shared as: M4A, which iOS encodes itself and other apps and
/// devices open. There is one file, in the temporary directory, and each share replaces it.
nonisolated enum TTSShareableAudioFile {
    /// The highest bit rate the system's AAC encoder takes for one channel at Speak's sample rate.
    private static let bitRate = 64_000

    private static let directoryName = "SpeakSharedAudio"
    private static let brandName = "KeyVox Speak"
    private static let fileExtension = "m4a"
    private static let fileNamePartSeparator = " - "
    private static let timestampFormat = "yyyy-MM-dd HH.mm.ss"
    private static let framesPerWrite = 32_768

    nonisolated enum Failure: Error {
        case bufferUnavailable
    }

    /// Writes the audio to the shareable file and returns where it is. A write that fails leaves
    /// no file behind.
    static func make(from audio: TTSShareableAudio) throws -> URL {
        let fileManager = FileManager.default
        let directoryURL = fileManager.temporaryDirectory
            .appendingPathComponent(directoryName, isDirectory: true)
        try? fileManager.removeItem(at: directoryURL)
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let fileURL = directoryURL.appendingPathComponent(fileName(for: audio), isDirectory: false)
        do {
            try write(audio, to: fileURL)
        } catch {
            try? fileManager.removeItem(at: directoryURL)
            throw error
        }
        return fileURL
    }

    /// The file's name: the brand, the voice, and when the Speak was made, in the device's time
    /// zone. The time is written the same way in every language and region, with no character a
    /// file name cannot hold.
    private static func fileName(for audio: TTSShareableAudio) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = timestampFormat

        let parts = [brandName, audio.voiceName, formatter.string(from: audio.createdAt)]
        return parts.compactMap { $0 }.joined(separator: fileNamePartSeparator) + "." + fileExtension
    }

    private static func write(_ audio: TTSShareableAudio, to fileURL: URL) throws {
        let file = try AVAudioFile(
            forWriting: fileURL,
            settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: audio.sampleRate,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: bitRate
            ],
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: file.processingFormat,
            frameCapacity: AVAudioFrameCount(framesPerWrite)
        ), let channel = buffer.floatChannelData?[0] else {
            throw Failure.bufferUnavailable
        }

        try audio.samples.withUnsafeBufferPointer { samples in
            guard let firstSample = samples.baseAddress else { return }

            var offset = 0
            while offset < samples.count {
                let frameCount = min(framesPerWrite, samples.count - offset)
                channel.update(from: firstSample + offset, count: frameCount)
                buffer.frameLength = AVAudioFrameCount(frameCount)
                try file.write(from: buffer)
                offset += frameCount
            }
        }
        file.close()
    }
}
