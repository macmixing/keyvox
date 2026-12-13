import Foundation
import KeyVoxCore

struct Evaluation: Encodable {
    let id: String
    let sha256: String
    let split: String
    let provider: String
    let languageCode: String?
    let paragraphsText: String
    let inlineText: String
    let seamOffsetsUTF16: [Int]
    let processedText: String

    @MainActor
    static func capture(
        clip: Clip, provider: String, service: any DictationTranscriptionProviding,
        frames: [Float], processor: TranscriptionPostProcessor
    ) async throws -> Evaluation {
        let result: TranscriptionProviderResult? = await withCheckedContinuation { continuation in
            service.transcribe(
                audioFrames: frames, useDictionaryHintPrompt: false, enableAutoParagraphs: true
            ) { continuation.resume(returning: $0) }
        }
        guard let result else { throw Failure.transcription(clip.id, provider) }
        guard let paragraphs = result.paragraphsText, let inline = result.inlineText,
              paragraphs == result.text else { throw Failure.missingVariants(clip.id, provider) }
        let processed = paragraphs.isEmpty ? "" : await processor.processAsync(
            paragraphs, dictionaryEntries: [], renderMode: .multiline,
            listFormattingEnabled: true, forceAllCaps: false, languageCode: result.languageCode
        )
        return Evaluation(
            id: clip.id, sha256: clip.sha256, split: clip.split,
            provider: provider, languageCode: result.languageCode,
            paragraphsText: paragraphs, inlineText: inline,
            seamOffsetsUTF16: seamOffsets(in: paragraphs),
            processedText: processed
        )
    }

    static func seamOffsets(in paragraphs: String) -> [Int] {
        paragraphs.ranges(of: "\n\n").map { $0.lowerBound.utf16Offset(in: paragraphs) }
    }
}
