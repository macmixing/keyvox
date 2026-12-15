import Foundation
import KeyVoxCore
import KeyVoxLinguistics

private struct Capture: Decodable {
    let id, split, provider, paragraphsText: String
}

private struct Output: Encodable {
    let id, provider: String
    /// The replayed paragraphs rendering equals the capture's, so the chunk joins line up.
    let matchesCapture: Bool
    let chunkJoinRedecodeTexts: [String?]
    let redecodes: Int
    /// Where each chunk join's silence boundary, each decoded pause and the recording end fall, in frames.
    let chunkJoinFrames: [Int]
    let decodedPauses: [[Int]]
    let frameCount: Int
}

/// Streams each dev capture's audio through the seam re-decode session the way a recording does, then
/// transcribes it and records the re-decoded text for each chunk join.
/// Usage: SeamReplay <captures.json> <wav-dir> <out.json> <ggml-base.bin> <parakeet-dir> <resources>
@main
enum SeamReplay {
    static let step = 1_600

    @MainActor
    static func main() async throws {
        let args = CommandLine.arguments
        guard args.count == 7 else { throw CocoaError(.fileReadInvalidFileName) }
        let rows = try JSONDecoder().decode([Capture].self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
        guard rows.allSatisfy({ $0.split == "dev" }) else { throw CocoaError(.fileReadCorruptFile) }
        let wav = URL(fileURLWithPath: args[2], isDirectory: true)
        let resources = URL(fileURLWithPath: args[6], isDirectory: true)
        let language = DictationLanguage(rawValue: "en")
        let analyzer = LinguisticAnalyzerFactory.healthRouted(
            portableResourceDirectory: { resources }, portableLanguageCode: language.rawValue
        )
        let whisper = WhisperService(modelPathResolver: { args[4] }, linguisticAnalyzer: analyzer)
        whisper.updateLanguage(language)
        let parakeet = ParakeetService(modelURLResolver: { URL(fileURLWithPath: args[5], isDirectory: true) })
        let services: [String: any DictationProvider & DictationSeamRedecoding] = ["whisper": whisper, "parakeet": parakeet]
        var warmed = Set<String>()
        var results: [Output] = []
        for row in rows where row.paragraphsText.contains("\n\n") {
            guard let service = services[row.provider] else { throw CocoaError(.fileReadCorruptFile) }
            let frames = try SpeechAudioFileLoader.load(url: wav.appendingPathComponent(row.id + ".wav"))
            if warmed.insert(row.provider).inserted { _ = await transcribe(service, frames) }
            guard let session = DictationSeamRedecodeSession(redecoder: service) else { throw CocoaError(.fileReadCorruptFile) }
            for start in stride(from: 0, to: frames.count, by: step) {
                session.append(Array(frames[start..<min(frames.count, start + step)]))
                // Decodes keep up with the audio, as they do while a user talks.
                await session.waitForScheduledDecodes()
            }
            let redecodes = await session.finish()
            guard let result = await transcribe(service, frames) else { throw CocoaError(.fileReadCorruptFile) }
            results.append(Output(
                id: row.id, provider: row.provider,
                matchesCapture: result.paragraphsText == row.paragraphsText,
                chunkJoinRedecodeTexts: redecodes.texts(atBoundaryFrames: result.chunkJoinFrames, engine: result.engine),
                redecodes: redecodes.redecodes.count,
                chunkJoinFrames: result.chunkJoinFrames,
                decodedPauses: redecodes.redecodes.map { [$0.pause.lowerBound, $0.pause.upperBound] },
                frameCount: frames.count
            ))
            FileHandle.standardError.write(Data("\(results.count) \(row.provider) \(row.id)\n".utf8))
        }
        try JSONEncoder().encode(results).write(to: URL(fileURLWithPath: args[3]), options: .atomic)
    }

    @MainActor
    static func transcribe(_ service: any DictationProvider, _ frames: [Float]) async -> TranscriptionProviderResult? {
        await withCheckedContinuation { continuation in
            service.transcribe(audioFrames: frames, useDictionaryHintPrompt: false, enableAutoParagraphs: true) {
                continuation.resume(returning: $0)
            }
        }
    }
}
