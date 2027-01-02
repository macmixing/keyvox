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
        let text = "I met Brian at the store and we had lunch."
        let corrected = "I met Brianne at the store and we had lunch."
        for engine in [RecordingCheckPolicy.Engine.whisper, .parakeet] {
            let kept = await checked(text, entries: ["Brianne"], differences: ["Brianne": fits], engine: engine)
            XCTAssertEqual(kept, corrected)
            let refused = await checked(text, entries: ["Brianne"], differences: ["Brianne": doesNotFit], engine: engine)
            XCTAssertEqual(refused, text)
            let unheard = await checked(text, entries: ["Brianne"], differences: [:], engine: engine)
            XCTAssertEqual(unheard, corrected)
        }
    }

    func testRefusalOnlyHoldsWhereTheRecordingWasChecked() async {
        let check = DictionaryRecordingCheck(postProcessor: postProcessor, dictionaryEntries: entries(["Brianne"]))
        let first = "I met Brian at the store."
        let outcome = await check?.check(first, against: speech(first, ["Brianne": doesNotFit]), languageCode: "en")
        let text = await finished(first + "\n\nThen Brian went home.", entries: ["Brianne"], findings: outcome?.findings ?? .none)
        XCTAssertEqual(text, first + "\n\nThen Brianne went home.")
    }

    func testChangesAroundADecisionAreStillMade() async {
        let text = await checked(
            "I met Brian on winnie sake and then Brian went home.",
            entries: ["Brianne", "Winnipesaukee"],
            differences: ["Brianne": fits, "Winnipesaukee": fits]
        )
        XCTAssertEqual(text, "I met Brianne on Winnipesaukee and then Brianne went home.")
    }

    func testATextCheckedInOneGoKeepsItsChanges() async {
        let text = "I met Brian at the store."
        let findings = await findings([text], entries: ["Brianne"]) { _ in ["Brianne": fits] }
        XCTAssertEqual(findings.selection(for: text)?.replacements.map(\.replacement), ["Brianne"])
        XCTAssertNil(findings.selection(for: text + " Then Brian went home."))
    }

    func testAnEntryIsFoundAcrossTheEndOfAChunk() async {
        let chunks = ["We rented a cabin on winnie", "pesaki for the summer."]
        let findings = await findings(chunks, entries: ["Winnipesaukee"]) { _ in [:] }
        let text = await finished(chunks.joined(separator: " "), entries: ["Winnipesaukee"], findings: findings)
        XCTAssertEqual(text, "We rented a cabin on Winnipesaukee for the summer.")
    }

    func testAShortChunkChangesLikeTheWholeTextWithoutAnAnswerOfTheRecording() async {
        let chunks = ["Cheers, Brian.", "I wanted to tell you that we had lunch at the store."]
        for chunks in [chunks, chunks.reversed()] {
            let findings = await findings(chunks, entries: ["Brianne"]) { _ in [:] }
            let joined = chunks.joined(separator: "\n\n")
            let unchecked = await finished(joined, entries: ["Brianne"], findings: .none)
            XCTAssertTrue(unchecked.contains("Brianne"))
            let text = await finished(joined, entries: ["Brianne"], findings: findings)
            XCTAssertEqual(text, unchecked)
        }
    }

    func testARefusedChunkOfOneWordLeavesTheSameWordElsewhere() async {
        let chunks = ["I met Brian at the store.", "Brian.", "Then Brian went home."]
        let findings = await findings(chunks, entries: ["Brianne"]) { ["Brianne": $0 == chunks[1] ? doesNotFit : fits] }
        let text = await finished(chunks.joined(separator: "\n\n"), entries: ["Brianne"], findings: findings)
        XCTAssertEqual(text, "I met Brianne at the store.\n\nBrian.\n\nThen Brianne went home.")
    }

    func testAnotherWayToWriteTheSameWordsIsNeverRefused() async {
        let text = await checked(
            "We rented a cabin on winnipesaukee for the summer.",
            entries: ["Winnipesaukee"],
            differences: ["Winnipesaukee": doesNotFit]
        )
        XCTAssertEqual(text, "We rented a cabin on Winnipesaukee for the summer.")
    }

    func testAKnownNameOnlyBecomesAnEntryTheRecordingFitsBetter() async {
        let text = "We had lunch with Devon yesterday."
        for (engine, slightlyLess) in [(RecordingCheckPolicy.Engine.whisper, Float(-7)), (.parakeet, -1)] {
            let added = await checked(text, entries: ["Devin"], differences: ["Devin": fits], engine: engine)
            XCTAssertEqual(added, "We had lunch with Devin yesterday.")
            let kept = await checked(text, entries: ["Devin"], differences: ["Devin": slightlyLess], engine: engine)
            XCTAssertEqual(kept, text)
        }
    }

    func testTheRecordingHasNoSayBetweenWordsThatSoundTheSame() async {
        for engine in [RecordingCheckPolicy.Engine.whisper, .parakeet] {
            let corrected = await checked("I met Reese at the store.", entries: ["Rhys"], differences: ["Rhys": doesNotFit], engine: engine)
            XCTAssertEqual(corrected, "I met Rhys at the store.")
            let text = "We had lunch with Anna Reese yesterday."
            let kept = await checked(text, entries: ["Rhys"], differences: ["Rhys": fits], engine: engine)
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

    func testALongWordIsNotReplacedByOneWithOtherSyllables() async {
        for heard in ["prednisolone", "Prednisolone", "pridnisolone", "pridness alone"] {
            let text = "The label says \(heard)."
            for engine in [RecordingCheckPolicy.Engine.whisper, .parakeet] {
                let kept = await checked(text, entries: ["prednisone"], differences: ["prednisone": fits], engine: engine)
                XCTAssertEqual(kept, text)
            }
        }
    }

    func testALongWordThatMayBeAnotherNeedsAnEntryThatFitsNearlyAsWell() async {
        let text = "We heard about hydroalysine yesterday."
        for (difference, result) in [(Float(-4), "We heard about hydroxyzine yesterday."), (-6, text)] {
            let checked = await checked(text, entries: ["hydroxyzine"], differences: ["hydroxyzine": difference])
            XCTAssertEqual(checked, result)
        }
    }

    func testAWordTheEngineWasSureOfNeedsAnEntryThatFitsNearlyAsWell() async {
        let text = "We had lunch with Devon yesterday."
        let check = DictionaryRecordingCheck(postProcessor: postProcessor, dictionaryEntries: entries(["Devin"]))
        for (heardLogProbability, result) in [(Float(-1), "We had lunch with Devin yesterday."), (-0.1, text)] {
            var speech = speech(text, ["Devin": -3.5])
            speech.tokenCount = 4
            speech.heardLogProbability = heardLogProbability
            let outcome = await check?.check(text, against: speech, languageCode: "en")
            XCTAssertEqual(outcome?.text, result)
        }
    }

    func testAnUnknownWordKeepsItsEntryWhereTheRecordingFitsItSomewhatLess() async {
        let text = "We rented a cabin on winapasaki for the summer."
        for engine in [RecordingCheckPolicy.Engine.whisper, .parakeet] {
            let corrected = await checked(text, entries: ["Winnipesaukee"], differences: ["Winnipesaukee": -6], engine: engine)
            XCTAssertEqual(corrected, "We rented a cabin on Winnipesaukee for the summer.")
        }
    }

    func testAnUnknownWordStaysBesideAnEntryThatDoesNotFit() async {
        let text = "We had lunch with zorbana yesterday."
        for engine in [RecordingCheckPolicy.Engine.whisper, .parakeet] {
            let corrected = await checked(text, entries: ["Zorbara"], differences: ["Zorbara": 0], engine: engine)
            XCTAssertEqual(corrected, "We had lunch with Zorbara yesterday.")
            let kept = await checked(text, entries: ["Zorbara"], differences: ["Zorbara": doesNotFit], engine: engine)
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

    /// What is found in the chunks of a dictation, whose recordings fit as `differences` says.
    private func findings(
        _ chunks: [String],
        entries phrases: [String],
        differences: (String) -> [String: Float]
    ) async -> DictionaryCheckFindings {
        let check = DictionaryRecordingCheck(postProcessor: postProcessor, dictionaryEntries: entries(phrases))
        var findings = DictionaryCheckFindings.none
        for chunk in chunks {
            let outcome = await check?.check(chunk, against: speech(chunk, differences(chunk)), languageCode: "en")
            findings.add(outcome?.findings ?? .none)
        }
        return findings
    }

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
