import CryptoKit
import Foundation
import KeyVoxCore
import KeyVoxLinguistics

enum Failure: Error {
    case arguments, modelUnavailable, invalidClip(String), transcription(String, String)
    case missingVariants(String, String), existingOutput(String)
}

struct Clip: Decodable {
    let id: String
    let split: String
    let audio: String
    let sha256: String

    func validate(includeHeldOut: Bool) throws {
        guard split == "dev" || split == "train" || (split == "test" && includeHeldOut),
              !id.isEmpty, id.allSatisfy({ $0.isLetter || $0.isNumber || "-_".contains($0) }),
              audio == "wav/\(id).wav" else { throw Failure.invalidClip(id) }
    }
}

@main
enum Runner {
    @MainActor
    static func main() async throws {
        let args = CommandLine.arguments
        guard args.count == 6 || (args.count == 7 && args.last == "--panel") else {
            throw Failure.arguments
        }
        let manifest = URL(fileURLWithPath: args[1])
        let output = URL(fileURLWithPath: args[2], isDirectory: true)
        let model = URL(fileURLWithPath: args[3])
        let directory = URL(fileURLWithPath: args[4], isDirectory: true)
        let resources = URL(fileURLWithPath: args[5], isDirectory: true)
        let language = DictationLanguage(rawValue: "en")
        let analyzer = LinguisticAnalyzerFactory.healthRouted(
            portableResourceDirectory: { resources }, portableLanguageCode: language.rawValue
        )
        let processor = TranscriptionPostProcessor(linguisticAnalyzer: analyzer)
        let whisper = WhisperService(modelPathResolver: { model.path }, linguisticAnalyzer: analyzer)
        whisper.updateLanguage(language)
        let parakeet = ParakeetService(modelURLResolver: { directory })
        let encoder = model.deletingPathExtension().path + "-encoder.mlmodelc"
        guard whisper.isModelReady, parakeet.isModelReady,
              FileManager.default.fileExists(atPath: encoder) else { throw Failure.modelUnavailable }
        defer {
            whisper.unloadModel()
            parakeet.unloadModel()
        }
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let providers: [(String, any DictationTranscriptionProviding)] = [
            ("whisper", whisper), ("parakeet", parakeet)
        ]
        var seen = Set<String>()
        for try await line in manifest.lines {
            let clip = try JSONDecoder().decode(Clip.self, from: Data(line.utf8))
            try clip.validate(includeHeldOut: args.last == "--panel")
            guard seen.insert(clip.id).inserted else { throw Failure.invalidClip(clip.id) }
            let file = output.appendingPathComponent(clip.id + ".json")
            guard !FileManager.default.fileExists(atPath: file.path) else {
                throw Failure.existingOutput(clip.id)
            }
            let url = manifest.deletingLastPathComponent().appendingPathComponent(clip.audio)
            let digest = SHA256.hash(data: try Data(contentsOf: url))
            guard digest.map({ String(format: "%02x", $0) }).joined() == clip.sha256 else {
                throw Failure.invalidClip(clip.id)
            }
            let frames = try SpeechAudioFileLoader.load(url: url)
            var rows = [Evaluation]()
            for (name, service) in providers {
                rows.append(try await Evaluation.capture(
                    clip: clip, provider: name, service: service, frames: frames, processor: processor
                ))
            }
            try JSONEncoder().encode(rows).write(to: file, options: .atomic)
        }
    }
}
