import Foundation
import KeyVoxTTS

/// Makes a voice from its source: encodes the whole source recording, as it is, and writes the
/// voice prompt file and a record of how it was made.
enum VoiceMaker {
    static let recordFileName = "voice.json"

    struct Record: Codable {
        let sourceRecording: String
        let sourceSHA256: String
        let sourceSeconds: Double
        let sampleRate: Int
        let promptFrames: Int
        let promptBytes: Int
        let promptSHA256: String
        let modelRepository: String
        let modelRevision: String
        let encoder: String
    }

    static func make(sourceURL: URL, outputURL: URL, store: ModelFileStore) throws {
        let sampleRate = PocketTTSModelSource.audioSampleRate
        let encoder = try VoicePromptEncoder(modelURL: store.encoderModelURL)
        let speech = try SpeechAudioReader.read(sourceURL, sampleRate: sampleRate)
        let level = AudioLevel(speech)
        guard !level.isClipped else {
            throw VoiceCreationError(String(
                format: "This source peaks at %.1f dBFS, which is clipping, and the voice would copy the distortion.",
                level.peakDBFS
            ))
        }

        let (prompt, frameCount) = try encoder.encode(speech)
        try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)
        let promptURL = outputURL.appendingPathComponent(VoicePromptFile.fileName)
        try VoicePromptFile.write(prompt, to: promptURL)

        let record = Record(
            sourceRecording: sourceURL.lastPathComponent,
            sourceSHA256: try FileSHA256.hex(of: sourceURL),
            sourceSeconds: Double(speech.count) / Double(sampleRate),
            sampleRate: sampleRate,
            promptFrames: frameCount,
            promptBytes: prompt.count * MemoryLayout<Float>.size,
            promptSHA256: try FileSHA256.hex(of: promptURL),
            modelRepository: PocketTTSModelSource.repositoryID,
            modelRevision: PocketTTSModelSource.revision,
            encoder: PocketTTSModelSource.voiceEncoderModelName
        )
        let encoderJSON = JSONEncoder()
        encoderJSON.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoderJSON.encode(record).write(to: outputURL.appendingPathComponent(recordFileName), options: .atomic)

        print(String(format: "Source: %.2f s, peak %.1f dBFS, average %.1f dBFS", record.sourceSeconds, level.peakDBFS, level.rmsDBFS))
        print("Voice prompt: \(record.promptFrames) frames, \(record.promptBytes) bytes, SHA-256 \(record.promptSHA256)")
        print("Wrote \(promptURL.path)")
    }
}
