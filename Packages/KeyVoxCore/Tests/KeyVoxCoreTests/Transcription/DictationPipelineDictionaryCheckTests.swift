import XCTest
@testable import KeyVoxCore

@MainActor
final class DictationPipelineDictionaryCheckTests: LinguisticAnalyzerTestCase {
    func testEveryVersionOfADictationHoldsWhatTheRecordingDecided() async {
        let provider = CheckingDictationProvider(
            text: "I met Brian at the lake. We rented a cabin on winnie sake.",
            differences: ["Brianne": -35, "Winnipesaukee": 8]
        )
        let pipeline = DictationPipeline(
            transcriptionProvider: SwitchableDictationProvider(initialProvider: provider),
            postProcessor: TranscriptionPostProcessor(),
            dictionaryEntriesProvider: { [DictionaryEntry(phrase: "Brianne"), DictionaryEntry(phrase: "Winnipesaukee")] },
            autoParagraphsEnabledProvider: { true },
            listFormattingEnabledProvider: { true },
            listRenderModeProvider: { .multiline },
            recordSpokenWords: { _ in },
            pasteText: { _ in }
        )
        let result = await withCheckedContinuation { continuation in
            pipeline.run(audioFrames: [0.1], useDictionaryHintPrompt: false, utteranceID: UUID()) {
                continuation.resume(returning: $0)
            }
        }

        XCTAssertEqual(result.deterministicVariants.count, 4)
        for variant in result.deterministicVariants {
            XCTAssertEqual(variant.text, "I met Brian at the lake. We rented a cabin on Winnipesaukee.")
        }
    }
}

/// Checks its text the way the speech services do.
@MainActor
private final class CheckingDictationProvider: DictationProvider, DictionaryCheckingProvider {
    let lastResultWasLikelyNoSpeech = false
    let isModelReady = true
    private let speech: FakeRecordedSpeech

    init(text: String, differences: [String: Float]) {
        speech = FakeRecordedSpeech(engine: .whisper, text: text, differences: differences)
    }

    func transcribe(
        audioFrames: [Float],
        useDictionaryHintPrompt: Bool,
        enableAutoParagraphs: Bool,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    ) {
        completion(nil)
    }

    func transcribe(
        audioFrames: [Float],
        useDictionaryHintPrompt: Bool,
        enableAutoParagraphs: Bool,
        dictionaryCheck: DictionaryRecordingCheck?,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    ) {
        Task {
            guard let checked = await dictionaryCheck?.check(speech.text, against: speech, languageCode: "en") else {
                return completion(nil)
            }
            completion(TranscriptionProviderResult(
                text: checked.text,
                languageCode: "en",
                paragraphsText: checked.text,
                inlineText: checked.text,
                dictionaryFindings: checked.findings
            ))
        }
    }

    func cancelTranscription() {}
    func updateDictionaryHintPrompt(_ prompt: String) {}
    func warmup() {}
    func unloadModel() {}
}
