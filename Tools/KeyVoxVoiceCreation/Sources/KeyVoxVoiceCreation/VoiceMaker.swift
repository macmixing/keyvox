import Foundation
import KeyVoxTTS

/// Makes a voice from one take: cuts the encoder's clip length out of the recording from the
/// given start, encodes it, and writes the clip, the voice prompt file, and a record of how it
/// was made.
enum VoiceMaker {
    static let clipFileName = "clip.wav"
    static let recordFileName = "voice.json"

    struct Record: Codable {
        let sourceRecording: String
        let startSeconds: Double
        let clipSeconds: Double
        let sampleRate: Int
        let promptFrames: Int
        let promptBytes: Int
        let promptSHA256: String
        let modelRepository: String
        let modelRevision: String
        let encoder: String
    }

    static func make(recordingURL: URL, startSeconds: Double, outputURL: URL, store: ModelFileStore) throws {
        let sampleRate = PocketTTSModelSource.audioSampleRate
        let encoder = try VoicePromptEncoder(modelURL: store.encoderModelURL)
        let samples = try SpeechAudioReader.read(recordingURL, sampleRate: sampleRate)
        let clipSeconds = Double(encoder.clipSampleCount) / Double(sampleRate)

        let startSample = Int((startSeconds * Double(sampleRate)).rounded())
        guard startSeconds >= 0, startSample + encoder.clipSampleCount <= samples.count else {
            throw VoiceCreationError(String(
                format: "The recording needs %.1f seconds of audio from %.2f s, and it is %.2f s long.",
                clipSeconds, startSeconds, Double(samples.count) / Double(sampleRate)
            ))
        }
        let clip = ClipCutter.clip(samples, startSample: startSample, length: encoder.clipSampleCount)
        let level = AudioLevel(clip)
        guard !level.isClipped else {
            throw VoiceCreationError(String(
                format: "This clip peaks at %.1f dBFS, which is clipping, and the voice would copy the distortion. Record it again with a lower input level.",
                level.peakDBFS
            ))
        }

        let prompt = try encoder.encode(clip)
        try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)
        let promptURL = outputURL.appendingPathComponent(VoicePromptFile.fileName)
        try VoicePromptFile.write(prompt, to: promptURL)
        try WAVFileWriter.write(clip, sampleRate: sampleRate, to: outputURL.appendingPathComponent(clipFileName))

        let record = Record(
            sourceRecording: recordingURL.lastPathComponent,
            startSeconds: startSeconds,
            clipSeconds: clipSeconds,
            sampleRate: sampleRate,
            promptFrames: encoder.promptFrameCount,
            promptBytes: prompt.count * MemoryLayout<Float>.size,
            promptSHA256: try FileSHA256.hex(of: promptURL),
            modelRepository: PocketTTSModelSource.repositoryID,
            modelRevision: PocketTTSModelSource.revision,
            encoder: PocketTTSModelSource.voiceEncoderModelName
        )
        let encoderJSON = JSONEncoder()
        encoderJSON.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoderJSON.encode(record).write(to: outputURL.appendingPathComponent(recordFileName), options: .atomic)

        print(String(format: "Clip: %.2f s to %.2f s, peak %.1f dBFS, average %.1f dBFS", startSeconds, startSeconds + clipSeconds, level.peakDBFS, level.rmsDBFS))
        print("Voice prompt: \(record.promptFrames) frames, \(record.promptBytes) bytes, SHA-256 \(record.promptSHA256)")
        print("Wrote \(promptURL.path)")
    }
}
