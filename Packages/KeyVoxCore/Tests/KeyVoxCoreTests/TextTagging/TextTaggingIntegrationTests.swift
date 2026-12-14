import XCTest
@testable import KeyVoxCore
import KeyVoxLinguistics

/// Drives the real protected-span resolver, post-processor and pipeline with a tagger whose edits
/// the test chooses, so each assertion observes what the integration accepts or rejects.
@MainActor
final class TextTaggingIntegrationTests: LinguisticAnalyzerTestCase {
    private let english = DictationLocaleContext(configuredLanguageCode: "en")

    // MARK: - Protected ranges

    func testDictionaryExactAndPhoneticMatchesAreLockedAndStillApplied() async {
        let raw = "we moved cue board notes into Cueboard today"
        let words = Self.words(raw)
        let heard = try! XCTUnwrap(Self.range(of: ["cue", "board"], in: words))
        let exact = try! XCTUnwrap(words.firstIndex(of: "Cueboard"))
        let notes = try! XCTUnwrap(words.firstIndex(of: "notes"))
        let tagger = ScriptedTagger { _ in [
            .replaceSpan(wordRange: heard, replacement: "queue bored"),
            .setCasing(wordIndex: exact, casing: .lowercase),
            .setCasing(wordIndex: notes, casing: .capitalized),
        ] }
        let processor = processor(tagger)
        let entries = [DictionaryEntry(phrase: "Cueboard")]

        let tagged = await processor.tagTextsAsync(
            inlineText: raw, paragraphsText: raw, dictionaryEntries: entries, localeContext: english
        )
        let output = processor.process(raw, dictionaryEntries: entries, renderMode: .singleLineInline,
                                       listFormattingEnabled: false, languageCode: "en")

        XCTAssertEqual(tagged.inlineText, raw.replacingOccurrences(of: "notes", with: "Notes"))
        XCTAssertTrue(tagger.inputs[0].lockedRanges.contains { Self.covers($0, "cue board", in: raw) })
        XCTAssertTrue(tagger.inputs[0].lockedRanges.contains { Self.covers($0, "Cueboard", in: raw) })
        XCTAssertEqual(output.components(separatedBy: "Cueboard").count - 1, 2)
        XCTAssertTrue(output.contains("Notes"))
    }

    func testEmailsWebsitesAndFileNamesAreNeverEdited() async {
        let raw = "Mail Jane.Doe@Example.com. Visit www.Example.com. Open Report.PDF. Thanks"
        let tagged = await tagEverything(raw)

        for protected in ["Jane.Doe@Example.com", "www.Example.com", "Report.PDF"] {
            XCTAssertTrue(tagged.contains(protected), protected)
        }
        XCTAssertTrue(tagged.hasPrefix("MAIL"))
        XCTAssertTrue(tagged.hasSuffix("THANKS"))
    }

    func testSpokenPunctuationCommandsAreNeverEdited() async {
        for raw in ["is it ready question mark", "see you soon comma friend"] {
            let owned = TerminalPunctuationNormalizer().spokenCommandRanges(in: raw)
                .map { (raw as NSString).substring(with: $0) }
            let tagged = await tagEverything(raw)

            XCTAssertFalse(owned.isEmpty, raw)
            for command in owned {
                XCTAssertTrue(tagged.contains(command), command)
            }
            XCTAssertTrue(tagged.hasPrefix(Self.words(raw)[0].uppercased()), raw)
        }
    }

    func testEllipsisMarksAndTheWordAfterThemStayWithTheirOwners() async {
        let raw = "well... Maybe later. Sure thing"
        let tagged = await tagEverything(raw)

        XCTAssertTrue(tagged.contains("... Maybe"))
        XCTAssertTrue(tagged.contains("LATER SURE"))
    }

    func testNumericCodeAndHandleTokensAreNeverEdited() async {
        let raw = "Call at 5:30 on 12/14 about v2.1 with @Dom and snake_case Names"
        let tagged = await tagEverything(raw)

        for protected in ["5:30", "12/14", "v2.1", "@Dom", "snake_case"] {
            XCTAssertTrue(tagged.contains(protected), protected)
        }
        XCTAssertTrue(tagged.hasSuffix("NAMES"))
    }

    func testSpansOverlappingAProtectedRangeAtStartMiddleOrEndAreRejectedWhole() async {
        let raw = "please open cue board notes now"
        let words = Self.words(raw)
        let cue = try! XCTUnwrap(words.firstIndex(of: "cue"))
        let entries = [DictionaryEntry(phrase: "Cueboard")]
        let spans = [
            (cue - 1)..<(cue + 1),
            (cue - 1)..<(cue + 3),
            (cue + 1)..<(cue + 3),
        ]
        for span in spans {
            let tagger = ScriptedTagger { _ in [.replaceSpan(wordRange: span, replacement: "replaced words")] }
            let tagged = await processor(tagger).tagTextsAsync(
                inlineText: raw, paragraphsText: raw, dictionaryEntries: entries, localeContext: english
            )
            XCTAssertEqual(tagged.inlineText, raw, "\(span)")
        }

        let free = ScriptedTagger { _ in [.replaceSpan(wordRange: 0..<1, replacement: "kindly")] }
        let tagged = await processor(free).tagTextsAsync(
            inlineText: raw, paragraphsText: raw, dictionaryEntries: entries, localeContext: english
        )
        XCTAssertEqual(tagged.inlineText, "kindly open cue board notes now")
    }

    // MARK: - Downstream normalizers keep ownership

    func testNumbersDatesTimesAndListsFormatAfterTagging() {
        for (raw, edited) in [
            ("the call is at five thirty pm on march third", "the Call is at five thirty pm on march third"),
            ("my list one apples two pears three plums", "my list one Apples two pears three plums"),
        ] {
            let target = Self.words(raw).firstIndex { Self.words(edited).contains($0.capitalized) && $0 != $0.capitalized }!
            let tagger = ScriptedTagger { _ in [.setCasing(wordIndex: target, casing: .capitalized)] }
            let output = processor(tagger).process(raw, dictionaryEntries: [], renderMode: .multiline, languageCode: "en")
            let expected = TranscriptionPostProcessor().process(edited, dictionaryEntries: [], renderMode: .multiline,
                                                                languageCode: "en")
            XCTAssertEqual(output, expected)
            XCTAssertNotEqual(output, edited)
        }
    }

    func testUnsupportedOrMissingLocaleStillReachesTheTaggerUnchanged() async {
        let tagger = ScriptedTagger { _ in [] }
        let context = DictationLocaleContext(configuredLanguageCode: "auto", hostRegionIdentifier: "CA")
        _ = await processor(tagger).tagTextsAsync(
            inlineText: "hello there", paragraphsText: "hello there", dictionaryEntries: [],
            localeContext: context.withASRLanguageCode("fr")
        )
        XCTAssertEqual(tagger.inputs.map(\.localeContext), [
            DictationLocaleContext(asrLanguageCode: "fr", configuredLanguageCode: "auto", hostRegionIdentifier: "CA")
        ])
    }

    // MARK: - Pipeline

    func testOneTaggingPassRepairsAndKeepsSeamsWithExpandingAndContractingEditsInAllFourVariants() async {
        let inline = "we went to the store. And bought some milk. Then we left the shop. It was late"
        let paragraphs = "we went to the store.\n\nAnd bought some milk.\n\nThen we left the shop.\n\nIt was late"
        let words = Self.words(inline)
        let and = try! XCTUnwrap(words.firstIndex(of: "And"))
        let then = try! XCTUnwrap(words.firstIndex(of: "Then"))
        let milk = try! XCTUnwrap(words.firstIndex(of: "milk"))
        let leftThe = try! XCTUnwrap(Self.range(of: ["left", "the"], in: words))
        let went = try! XCTUnwrap(words.firstIndex(of: "went"))
        let edits: [DictationTextTagEdit] = [
            .replaceBoundary(wordIndex: and, replacement: .space),
            .setCasing(wordIndex: and, casing: .lowercase),
            .replaceBoundary(wordIndex: then, replacement: .comma),
            .setCasing(wordIndex: then, casing: .lowercase),
            .replaceSpan(wordRange: milk..<(milk + 1), replacement: "oat milk"),
            .replaceSpan(wordRange: leftThe, replacement: "exited"),
            .replaceSpan(wordRange: went..<(went + 1), replacement: "walked over"),
        ]
        let tagger = ScriptedTagger { _ in edits }
        let editedInline = "we walked over to the store and bought some oat milk, then we exited shop. It was late"
        let editedParagraphs = "we walked over to the store and bought some oat milk, then we exited shop.\n\nIt was late"

        let result = await runPipeline(
            provider: StubProvider(inline: inline, paragraphs: paragraphs, paragraphsSelected: true),
            tagger: tagger
        )

        XCTAssertEqual(tagger.inputs.count, 1)
        XCTAssertEqual(tagger.inputs.first?.text, inline)
        XCTAssertEqual(tagger.inputs.first?.localeContext.asrLanguageCode, "en")
        XCTAssertEqual(result.deterministicVariants.count, 4)
        let reference = TranscriptionPostProcessor()
        for variant in result.deterministicVariants {
            let expected = reference.process(
                variant.paragraphsEnabled ? editedParagraphs : editedInline,
                dictionaryEntries: [],
                renderMode: variant.paragraphsEnabled || variant.listsEnabled ? .multiline : .singleLineInline,
                listFormattingEnabled: variant.listsEnabled,
                languageCode: "en"
            )
            XCTAssertEqual(variant.text, expected, "\(variant.paragraphsEnabled) \(variant.listsEnabled)")
            XCTAssertEqual(Self.words(variant.text), Self.words(result.deterministicVariants[0].text))
        }
        XCTAssertEqual(result.baseText, result.deterministicVariants.first {
            $0.paragraphsEnabled && $0.listsEnabled
        }?.text)
        XCTAssertTrue(result.baseText.contains("shop.\n\nIt was late"))
        XCTAssertFalse(result.baseText.contains("store.\n\n"))
    }

    func testInlineEditsApplyToBothRenderingsOnlyWhenTheirWordsMatch() async {
        let inline = "send it now. Then call me"
        let paragraphs = "send it now.\n\nThen call me"
        let then = Self.words(inline).firstIndex(of: "Then")!
        let tagger = ScriptedTagger { _ in [.setCasing(wordIndex: then, casing: .lowercase)] }
        let processor = processor(tagger)

        let tagged = await processor.tagTextsAsync(
            inlineText: inline, paragraphsText: paragraphs, dictionaryEntries: [], localeContext: english
        )
        let mismatched = await processor.tagTextsAsync(
            inlineText: inline, paragraphsText: paragraphs + " later", dictionaryEntries: [], localeContext: english
        )

        XCTAssertEqual(tagged.inlineText, "send it now. then call me")
        XCTAssertEqual(tagged.paragraphsText, "send it now.\n\nthen call me")
        XCTAssertEqual(mismatched.inlineText, inline)
        XCTAssertEqual(mismatched.paragraphsText, paragraphs + " later")
    }

    func testCapsLockStillUppercasesTaggedOutputLast() async {
        let raw = "Please Send The report"
        let send = Self.words(raw).firstIndex(of: "Send")!
        let tagger = ScriptedTagger { _ in [.setCasing(wordIndex: send, casing: .lowercase)] }

        let result = await runPipeline(
            provider: StubProvider(inline: raw, paragraphs: raw, paragraphsSelected: false),
            tagger: tagger,
            capsLock: true
        )

        XCTAssertTrue(result.uncappedFinalText.contains("send"))
        XCTAssertEqual(result.finalText, result.uncappedFinalText.uppercased())
    }

    // MARK: - Helpers

    private func processor(_ tagger: ScriptedTagger) -> TranscriptionPostProcessor {
        TranscriptionPostProcessor(linguisticAnalyzer: TextLinguistics.provider, textTagger: { tagger })
    }

    /// Asks for every boundary to be removed and every word to be uppercased.
    private func tagEverything(_ raw: String) async -> String {
        let tagger = ScriptedTagger { input in
            let words = DictationWordSpan.tokenize(input.text)
            return words.indices.flatMap { index -> [DictationTextTagEdit] in
                let casing = DictationTextTagEdit.setCasing(wordIndex: index, casing: .allCaps)
                return words[index].boundary == nil
                    ? [casing]
                    : [.replaceBoundary(wordIndex: index, replacement: .space), casing]
            }
        }
        return await processor(tagger).tagTextsAsync(
            inlineText: raw, paragraphsText: raw, dictionaryEntries: [], localeContext: english
        ).inlineText
    }

    private func runPipeline(
        provider: StubProvider,
        tagger: ScriptedTagger,
        capsLock: Bool = false
    ) async -> DictationPipelineResult {
        let pipeline = DictationPipeline(
            transcriptionProvider: provider,
            postProcessor: processor(tagger),
            dictionaryEntriesProvider: { [] },
            autoParagraphsEnabledProvider: { provider.paragraphsSelected },
            listFormattingEnabledProvider: { true },
            capsLockEnabledProvider: { capsLock },
            listRenderModeProvider: { .multiline },
            localeContextProvider: { [english] in english },
            recordSpokenWords: { _ in },
            pasteText: { _ in },
            outputProcessingRequiresDeterministicVariantsProvider: { true }
        )
        return await withCheckedContinuation { continuation in
            pipeline.run(audioFrames: [0.1], useDictionaryHintPrompt: false) { continuation.resume(returning: $0) }
        }
    }

    private static func words(_ text: String) -> [String] {
        let source = text as NSString
        return DictationWordSpan.tokenize(text).map { source.substring(with: $0.range) }
    }

    private static func range(of sequence: [String], in words: [String]) -> Range<Int>? {
        words.indices.first { start in
            start + sequence.count <= words.count && Array(words[start..<(start + sequence.count)]) == sequence
        }.map { $0..<($0 + sequence.count) }
    }

    private static func covers(_ lock: NSRange, _ substring: String, in text: String) -> Bool {
        let target = (text as NSString).range(of: substring)
        return NSIntersectionRange(lock, target) == target
    }
}

private final class ScriptedTagger: DictationTextTagging, @unchecked Sendable {
    private let lock = NSLock()
    private let script: (DictationTextTaggerInput) -> [DictationTextTagEdit]
    private var recorded: [DictationTextTaggerInput] = []

    init(_ script: @escaping (DictationTextTaggerInput) -> [DictationTextTagEdit]) {
        self.script = script
    }

    var inputs: [DictationTextTaggerInput] { lock.withLock { recorded } }

    func tag(_ input: DictationTextTaggerInput) -> [DictationTextTagEdit] {
        lock.withLock { recorded.append(input) }
        return script(input)
    }
}

@MainActor
private final class StubProvider: DictationTranscriptionProviding {
    let inline: String
    let paragraphs: String
    let paragraphsSelected: Bool
    let lastResultWasLikelyNoSpeech = false

    init(inline: String, paragraphs: String, paragraphsSelected: Bool) {
        self.inline = inline
        self.paragraphs = paragraphs
        self.paragraphsSelected = paragraphsSelected
    }

    func transcribe(
        audioFrames: [Float],
        useDictionaryHintPrompt: Bool,
        enableAutoParagraphs: Bool,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    ) {
        completion(TranscriptionProviderResult(
            text: enableAutoParagraphs ? paragraphs : inline,
            languageCode: "en",
            paragraphsText: paragraphs,
            inlineText: inline
        ))
    }
}
