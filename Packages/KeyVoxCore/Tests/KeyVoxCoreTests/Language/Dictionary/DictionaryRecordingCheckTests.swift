import KeyVoxLinguistics
import XCTest
@testable import KeyVoxCore

/// What the recording of a dictation changes about its dictionary entries.
@MainActor
final class DictionaryRecordingCheckTests: LinguisticAnalyzerTestCase {
    private let fits: Float = 8
    private let doesNotFit: Float = -35

    func testRecordingAddsAnEntryThatOnlySoundsSomewhatLikeTheWords() async {
        let text = "We rented a cabin on winnie sake for the summer."
        for engine in [RecordingCheckPolicy.Engine.whisper, .parakeet] {
            let unheard = await checked(text, entries: ["Winnipesaukee"], differences: [:], engine: engine)
            XCTAssertEqual(unheard, text)
            let added = await checked(text, entries: ["Winnipesaukee"], differences: ["Winnipesaukee": fits], engine: engine)
            XCTAssertEqual(added, "We rented a cabin on Winnipesaukee for the summer.")
            let refused = await checked(text, entries: ["Winnipesaukee"], differences: ["Winnipesaukee": doesNotFit], engine: engine)
            XCTAssertEqual(refused, text)
        }
    }

    func testRecordingRefusesAnEntryInPlaceOfKnownWords() async {
        let text = "I met Reese at the store and we had lunch."
        let corrected = "I met Rhys at the store and we had lunch."
        for engine in [RecordingCheckPolicy.Engine.whisper, .parakeet] {
            let kept = await checked(text, entries: ["Rhys"], differences: ["Rhys": fits], engine: engine)
            XCTAssertEqual(kept, corrected)
            let refused = await checked(text, entries: ["Rhys"], differences: ["Rhys": doesNotFit], engine: engine)
            XCTAssertEqual(refused, text)
            let unheard = await checked(text, entries: ["Rhys"], differences: [:], engine: engine)
            XCTAssertEqual(unheard, corrected)
        }
    }

    func testRefusalOnlyHoldsWhereTheRecordingWasChecked() async {
        let check = DictionaryRecordingCheck(postProcessor: postProcessor, dictionaryEntries: entries(["Rhys"]))
        let first = "I met Reese at the store."
        let outcome = await check?.check(first, against: speech(first, ["Rhys": doesNotFit]), languageCode: "en")
        let text = await finished(first + "\n\nThen Reese went home.", entries: ["Rhys"], findings: outcome?.findings ?? .none)
        XCTAssertEqual(text, first + "\n\nThen Rhys went home.")
    }

    func testChangesAroundADecisionAreStillMade() async {
        let text = await checked(
            "I met Reese on winnie sake and then Reese went home.",
            entries: ["Rhys", "Winnipesaukee"],
            differences: ["Rhys": fits, "Winnipesaukee": fits]
        )
        XCTAssertEqual(text, "I met Rhys on Winnipesaukee and then Rhys went home.")
    }

    func testChunksKeepTheirChangesInTheWholeText() async {
        let check = DictionaryRecordingCheck(postProcessor: postProcessor, dictionaryEntries: entries(["Rhys"]))
        func findings(_ chunks: [String]) async -> DictionaryCheckFindings {
            var findings = DictionaryCheckFindings.none
            for chunk in chunks {
                let outcome = await check?.check(chunk, against: speech(chunk, ["Rhys": fits]), languageCode: "en")
                findings.add(outcome?.findings ?? .none)
            }
            return findings
        }
        let first = "I met Reese at the store."
        let second = "Then Reese went home."
        let settled = await findings([first, second]).selection(for: first + "\n\n" + second)
        XCTAssertEqual(settled?.selection.replacements.map(\.range.location), [6, 32])
        let partly = await findings([first]).selection(for: first + " " + second)
        XCTAssertNil(partly)
        // The words on both sides of such a seam may be one entry.
        let split = await findings(["I met Reese", "at the store."]).selection(for: first)
        XCTAssertEqual(split?.openSeams, [12])
    }

    func testAChunkThatEndsInsideASentenceKeepsItsChangesUnlessAnEntryRunsOn() async {
        func text(_ chunks: [String], entries phrases: [String]) async -> (text: String, isSettled: Bool) {
            let check = DictionaryRecordingCheck(postProcessor: postProcessor, dictionaryEntries: entries(phrases))
            var findings = DictionaryCheckFindings.none
            for chunk in chunks {
                let outcome = await check?.check(chunk, against: speech(chunk, [:]), languageCode: "en")
                findings.add(outcome?.findings ?? .none)
            }
            let joined = chunks.joined(separator: " ")
            let isSettled = await postProcessor.withDictionaryMatcher(
                entries: entries(phrases),
                languageCode: "en"
            ) { [findings] in $0.settledReplacements(in: joined, findings: findings) != nil }
            return (await finished(joined, entries: phrases, findings: findings), isSettled)
        }
        let apart = await text(["I met Reese at the", "store and then Reese went home."], entries: ["Rhys"])
        XCTAssertEqual(apart.text, "I met Rhys at the store and then Rhys went home.")
        XCTAssertTrue(apart.isSettled)
        let across = await text(["We rented a cabin on winnie", "pesaki for the summer."], entries: ["Winnipesaukee"])
        XCTAssertEqual(across.text, "We rented a cabin on Winnipesaukee for the summer.")
        XCTAssertFalse(across.isSettled)
    }

    func testAnotherWayToWriteTheSameWordsIsNeverRefused() async {
        let text = await checked(
            "We rented a cabin on winnipesaukee for the summer.",
            entries: ["Winnipesaukee"],
            differences: ["Winnipesaukee": doesNotFit]
        )
        XCTAssertEqual(text, "We rented a cabin on Winnipesaukee for the summer.")
    }

    func testAKnownNameOnlyBecomesAnEntryTheRecordingFitsAboutAsWell() async {
        let text = "We had lunch with Devon yesterday."
        for engine in [RecordingCheckPolicy.Engine.whisper, .parakeet] {
            let added = await checked(text, entries: ["Devin"], differences: ["Devin": 0], engine: engine)
            XCTAssertEqual(added, "We had lunch with Devin yesterday.")
            let kept = await checked(text, entries: ["Devin"], differences: ["Devin": -6], engine: engine)
            XCTAssertEqual(kept, text)
        }
    }

    func testRecordingAddsAnEntryInsideALongerName() async {
        let text = "We had lunch with Anna Devon yesterday."
        let unheard = await checked(text, entries: ["Devin"], differences: [:])
        XCTAssertEqual(unheard, text)
        let added = await checked(text, entries: ["Devin"], differences: ["Devin": 0])
        XCTAssertEqual(added, "We had lunch with Anna Devin yesterday.")
    }

    func testALongEntryOnlyLooselyLikeTheWordsStillHasToFitTheRecording() async {
        let text = "We rented a cabin on winnie sake for the summer."
        for engine in [RecordingCheckPolicy.Engine.whisper, .parakeet] {
            let check = DictionaryRecordingCheck(postProcessor: postProcessor, dictionaryEntries: entries(["Winnipesaukee"]))
            var speech = speech(text, ["Winnipesaukee": -12], engine: engine)
            speech.tokenCount = 8
            let outcome = await check?.check(text, against: speech, languageCode: "en")
            XCTAssertEqual(outcome?.text, text)
        }
    }

    func testAKnownNameIsNotReplacedByOneWithOtherSyllables() async {
        let text = "We had lunch with Isabella yesterday."
        let kept = await checked(text, entries: ["Isabel"], differences: ["Isabel": 0])
        XCTAssertEqual(kept, text)
    }

    func testAnUnknownWordKeepsItsEntryAgainstTheRecording() async {
        let text = await checked(
            "We rented a cabin on winapasaki for the summer.",
            entries: ["Winnipesaukee"],
            differences: ["Winnipesaukee": doesNotFit]
        )
        XCTAssertEqual(text, "We rented a cabin on Winnipesaukee for the summer.")
    }

    func testAnUnknownWordStaysBesideAnEntryWithOtherConsonantsThatDoesNotFit() async {
        let text = "We had lunch with zorbana yesterday."
        for engine in [RecordingCheckPolicy.Engine.whisper, .parakeet] {
            let corrected = await checked(text, entries: ["Zorbara"], differences: ["Zorbara": 0], engine: engine)
            XCTAssertEqual(corrected, "We had lunch with Zorbara yesterday.")
            let kept = await checked(text, entries: ["Zorbara"], differences: ["Zorbara": -12], engine: engine)
            XCTAssertEqual(kept, text)
        }
    }

    func testRecordingNeverAddsAnEntryAcrossASentenceEnd() async throws {
        let sentence = ". Sinny told us a story."
        let text = "They named the boat nemo" + sentence
        let check = DictionaryRecordingCheck(postProcessor: postProcessor, dictionaryEntries: entries(["Mnemosyne"]))
        let outcome = await check?.check(text, against: speech(text, ["Mnemosyne": fits]), languageCode: "en")
        XCTAssertTrue(try XCTUnwrap(outcome).text.hasSuffix(sentence))
    }

    func testTextInAnotherLanguageIsNotCompared() async {
        let text = "We rented a cabin on winnie sake for the summer."
        let checked = await checked(text, entries: ["Winnipesaukee"], differences: ["Winnipesaukee": fits], language: "fr")
        XCTAssertEqual(checked, text)
    }

    func testAnEmptyDictionaryNeedsNoCheck() {
        XCTAssertNil(DictionaryRecordingCheck(postProcessor: postProcessor, dictionaryEntries: []))
    }

    func testRecordedTextIsFoundDespiteOtherSpacesAndCapitals() throws {
        let recorded = " hello  Zoë, it's me"
        let alignment = try XCTUnwrap(RecordedTextAlignment(text: "Hello Zoë, it's me", recordedText: recorded))
        let name = try XCTUnwrap(alignment.recordedRange(of: NSRange(location: 6, length: 3)))
        XCTAssertEqual(String(decoding: Array(recorded.utf8)[name], as: UTF8.self), "Zoë")
        let end = try XCTUnwrap(alignment.recordedRange(of: NSRange(location: 11, length: 7)))
        XCTAssertEqual(String(decoding: Array(recorded.utf8)[end], as: UTF8.self), "it's me")
        XCTAssertNil(RecordedTextAlignment(text: "Hello Zoë, it's you", recordedText: recorded))
    }

    private let postProcessor = TranscriptionPostProcessor()

    private func entries(_ phrases: [String]) -> [DictionaryEntry] {
        phrases.map { DictionaryEntry(phrase: $0) }
    }

    private func speech(
        _ text: String,
        _ differences: [String: Float],
        engine: RecordingCheckPolicy.Engine = .whisper
    ) -> FakeRecordedSpeech {
        FakeRecordedSpeech(engine: engine, text: " " + text, differences: differences)
    }

    /// The text at the end of the cleanup, whose matcher must not undo what the recording decided.
    private func checked(
        _ text: String,
        entries phrases: [String],
        differences: [String: Float],
        engine: RecordingCheckPolicy.Engine = .whisper,
        language: String = "en"
    ) async -> String {
        let outcome = await DictionaryRecordingCheck(postProcessor: postProcessor, dictionaryEntries: entries(phrases))?
            .check(text, against: speech(text, differences, engine: engine), languageCode: language)
        return await finished(
            outcome?.text ?? text,
            entries: phrases,
            findings: outcome?.findings ?? .none,
            language: language
        )
    }

    private func finished(
        _ text: String,
        entries phrases: [String],
        findings: DictionaryCheckFindings,
        language: String = "en"
    ) async -> String {
        await postProcessor.processAsync(
            text,
            renderMode: .multiline,
            listFormattingEnabled: true,
            context: TranscriptionCleanupContext(
                dictionaryEntries: entries(phrases),
                languageCode: language,
                dictionaryFindings: findings
            )
        )
    }
}
