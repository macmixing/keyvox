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
        let exact = try! XCTUnwrap(words.firstIndex(of: "Cueboard"))
        let notes = try! XCTUnwrap(words.firstIndex(of: "notes"))
        let tagger = ScriptedTagger { _ in [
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

    func testOneTaggingPassRepairsAndKeepsSeamsInAllFourVariants() async {
        let inline = "we went to the store. And bought some milk. Then we left the shop. It was late"
        let paragraphs = "we went to the store.\n\nAnd bought some milk.\n\nThen we left the shop.\n\nIt was late"
        let words = Self.words(inline)
        let and = try! XCTUnwrap(words.firstIndex(of: "And"))
        let then = try! XCTUnwrap(words.firstIndex(of: "Then"))
        let edits: [DictationTextTagEdit] = [
            .replaceBoundary(wordIndex: and, replacement: .space),
            .setCasing(wordIndex: and, casing: .lowercase),
            .replaceBoundary(wordIndex: then, replacement: .comma),
            .setCasing(wordIndex: then, casing: .lowercase),
        ]
        let tagger = ScriptedTagger { _ in edits }
        let editedInline = "we went to the store and bought some milk, then we left the shop. It was late"
        let editedParagraphs = "we went to the store and bought some milk, then we left the shop.\n\nIt was late"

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

    func testTaggerLearnsTheEngineAndOnlyTheSentenceBreaksWhereChunksWereJoined() async {
        let inline = "send it now. Then call me. Bye"
        let paragraphs = "send it now.\n\nThen call me. Bye"
        let then = Self.words(inline).firstIndex(of: "Then")!
        let tagger = ScriptedTagger { _ in [] }

        _ = await runPipeline(
            provider: StubProvider(inline: inline, paragraphs: paragraphs, paragraphsSelected: true, engine: .parakeet),
            tagger: tagger
        )

        XCTAssertEqual(tagger.inputs.count, 1)
        XCTAssertEqual(tagger.inputs.first?.engine, .parakeet)
        XCTAssertEqual(tagger.inputs.first?.chunkJoinWordIndices, IndexSet(integer: then))
    }

    func testAnEngineThatReportsNoLanguageIsTaggedInTheLanguageItsTextIsWrittenInUnderAutomaticDetection() async {
        let paragraphs = "we went to the store.\n\nAnd bought some milk before we went back home for the night"
        let inline = paragraphs.replacingOccurrences(of: "\n\n", with: " ")
        let automatic = DictationLocaleContext(configuredLanguageCode: DictationLanguage.automatic.rawValue)
        for (configured, expected) in [(automatic, "en"), (english, nil)] {
            let tagger = ScriptedTagger { _ in [] }

            _ = await runPipeline(
                provider: StubProvider(inline: inline, paragraphs: paragraphs, paragraphsSelected: true,
                                       engine: .parakeet, languageCode: nil),
                tagger: tagger,
                localeContext: configured
            )

            XCTAssertEqual(tagger.inputs.first?.localeContext.asrLanguageCode, expected)
            XCTAssertEqual(tagger.inputs.first?.localeContext.configuredLanguageCode, configured.configuredLanguageCode)
        }
    }

    func testTheTaggerLearnsWhatTheEngineHeardWhenItRedecodedTheChunkJoinDuringRecording() async throws {
        let paragraphs = "we went home.\n\nThen we slept"
        let join = try XCTUnwrap(DictationChunkJoins.wordIndices(inParagraphs: paragraphs).first)
        let audio = Self.tone(4) + Array(repeating: 0, count: 2 * 16_000) + Self.tone(4)
        let boundary = try XCTUnwrap(AudioParagraphChunker().split(audio).silenceBoundaryFrames.first)
        for (heard, joins) in [(paragraphs.replacingOccurrences(of: ".\n\nThen", with: " then"), true),
                               (paragraphs.replacingOccurrences(of: "\n\n", with: " "), false)] {
            let session = try XCTUnwrap(DictationSeamRedecodeSession(redecoder: FixedRedecoder(text: heard)))
            for start in stride(from: 0, to: audio.count, by: 1_600) {
                session.append(Array(audio[start..<min(audio.count, start + 1_600)]))
                await session.waitForScheduledDecodes()
            }
            let tagger = ScriptedTagger { _ in [] }

            _ = await runPipeline(
                provider: StubProvider(inline: paragraphs.replacingOccurrences(of: "\n\n", with: " "), paragraphs: paragraphs,
                                       paragraphsSelected: true, engine: .whisper, chunkJoinFrames: [boundary]),
                tagger: tagger,
                seamRedecodes: session
            )

            XCTAssertEqual(tagger.inputs.first?.chunkJoinRedecodes, [join: joins])
        }
    }

    func testCancellingTheDictationWhileItWaitsForTheLastRedecodeSkipsTranscription() async throws {
        let audio = Self.tone(4) + Array(repeating: 0, count: 2 * 16_000) + Self.tone(4)
        for cancels in [false, true] {
            let redecoder = GatedRedecoder()
            redecoder.started = expectation(description: "decode in flight")
            let session = try XCTUnwrap(DictationSeamRedecodeSession(redecoder: redecoder))
            for start in stride(from: 0, to: audio.count, by: 1_600) {
                session.append(Array(audio[start..<min(audio.count, start + 1_600)]))
            }
            await fulfillment(of: [redecoder.started!], timeout: 5)
            let provider = StubProvider(inline: "we slept", paragraphs: "we slept", paragraphsSelected: true, engine: .whisper)
            let transcribed = expectation(description: "transcribed")
            transcribed.isInverted = cancels
            provider.transcribed = { transcribed.fulfill() }

            pipeline(provider: provider, tagger: ScriptedTagger { _ in [] })
                .run(audioFrames: [0.1], useDictionaryHintPrompt: false, seamRedecodes: session) { _ in }
            if cancels { session.cancel() }
            redecoder.release()

            await fulfillment(of: [transcribed], timeout: 1)
        }
    }

    func testJoinedSentenceLowercasesItsFirstWordUnlessItIsAName() async {
        for (raw, word, isName) in [("we went home. Then we slept", "Then", false), ("I met. Sarah yesterday", "Sarah", true)] {
            let index = Self.words(raw).firstIndex(of: word)!
            let tagger = ScriptedTagger { _ in [.replaceBoundary(wordIndex: index, replacement: .space)] }
            let gap = (raw as NSString).range(of: ". " + word)

            let tagged = await processor(tagger).tagTextsAsync(
                inlineText: raw, paragraphsText: raw, dictionaryEntries: [], localeContext: english
            )

            let joined = (raw as NSString).replacingCharacters(in: gap, with: " " + (isName ? word : word.lowercased()))
            XCTAssertEqual(tagged.inlineText, joined, raw)
        }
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
        capsLock: Bool = false,
        localeContext: DictationLocaleContext? = nil,
        seamRedecodes: DictationSeamRedecodeSession? = nil
    ) async -> DictationPipelineResult {
        let dictation = pipeline(provider: provider, tagger: tagger, capsLock: capsLock, localeContext: localeContext)
        return await withCheckedContinuation { continuation in
            dictation.run(audioFrames: [0.1], useDictionaryHintPrompt: false, seamRedecodes: seamRedecodes) {
                continuation.resume(returning: $0)
            }
        }
    }

    private func pipeline(
        provider: StubProvider,
        tagger: ScriptedTagger,
        capsLock: Bool = false,
        localeContext: DictationLocaleContext? = nil
    ) -> DictationPipeline {
        let localeContext = localeContext ?? english
        return DictationPipeline(
            transcriptionProvider: provider,
            postProcessor: processor(tagger),
            dictionaryEntriesProvider: { [] },
            autoParagraphsEnabledProvider: { provider.paragraphsSelected },
            listFormattingEnabledProvider: { true },
            capsLockEnabledProvider: { capsLock },
            listRenderModeProvider: { .multiline },
            localeContextProvider: { localeContext },
            recordSpokenWords: { _ in },
            pasteText: { _ in },
            outputProcessingRequiresDeterministicVariantsProvider: { true }
        )
    }

    private static func tone(_ seconds: Int) -> [Float] {
        (0..<(seconds * 16_000)).map { 0.3 * sin(Float($0) * 0.05) }
    }

    private static func words(_ text: String) -> [String] {
        let source = text as NSString
        return DictationWordSpan.tokenize(text).map { source.substring(with: $0.range) }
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
    let engine: DictationTranscriptionEngine?
    let chunkJoinFrames: [Int]
    let languageCode: String?
    let lastResultWasLikelyNoSpeech = false
    var transcribed: () -> Void = {}

    init(inline: String, paragraphs: String, paragraphsSelected: Bool, engine: DictationTranscriptionEngine? = nil,
         chunkJoinFrames: [Int] = [], languageCode: String? = "en") {
        self.inline = inline
        self.paragraphs = paragraphs
        self.paragraphsSelected = paragraphsSelected
        self.engine = engine
        self.chunkJoinFrames = chunkJoinFrames
        self.languageCode = languageCode
    }

    func transcribe(
        audioFrames: [Float],
        useDictionaryHintPrompt: Bool,
        enableAutoParagraphs: Bool,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    ) {
        transcribed()
        completion(TranscriptionProviderResult(
            text: enableAutoParagraphs ? paragraphs : inline,
            languageCode: languageCode,
            paragraphsText: paragraphs,
            inlineText: inline,
            engine: engine,
            chunkJoinFrames: chunkJoinFrames
        ))
    }
}

/// Holds its decode until released.
@MainActor
private final class GatedRedecoder: DictationSeamRedecoding {
    var started: XCTestExpectation?
    private var gate: CheckedContinuation<Void, Never>?
    var seamRedecodeEngine: DictationTranscriptionEngine? { .whisper }

    func redecodeSeam(_ audio: [Float], pause: Range<Int>) async -> String? {
        started?.fulfill()
        await withCheckedContinuation { gate = $0 }
        return "we slept"
    }

    func release() {
        gate?.resume()
        gate = nil
    }
}

@MainActor
private final class FixedRedecoder: DictationSeamRedecoding {
    let text: String
    init(text: String) { self.text = text }
    var seamRedecodeEngine: DictationTranscriptionEngine? { .whisper }
    func redecodeSeam(_ audio: [Float], pause: Range<Int>) async -> String? { text }
}
