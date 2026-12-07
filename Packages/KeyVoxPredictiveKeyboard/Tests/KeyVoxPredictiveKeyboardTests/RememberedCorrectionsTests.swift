import XCTest
@testable import KeyVoxPredictiveKeyboard

/// Typing remembers the corrections the user turns down, against the bundled language data:
/// undoing one keeps it off while the keyboard runs, keeping the typed word in the bar keeps it
/// off after a restart too, and choosing it again lets it apply. Unknown words the user keeps are
/// learned on their second use, as written, and dictionary words teach nothing but the capitals
/// the user gives them within a sentence.
final class RememberedCorrectionsTests: XCTestCase {
    private var computer: PredictionComputer!
    private let start = Date(timeIntervalSince1970: 1_000_000)

    override func setUpWithError() throws {
        computer = PredictionComputer(engine: try PredictiveEngine(language: .english))
    }

    func testUndoneCorrectionStaysOffWhileTheKeyboardRuns() throws {
        let memory = TypingMemory()
        let session = PredictiveTypingSession(language: .english, memory: memory, now: { self.start })
        let correction = try spaceCorrection(of: "teh", session: session)
        XCTAssertNotNil(correction)
        let deleted = try correctedAndSeparatorDeleted("teh", session: session)
        let bar = try result(for: deleted, session: session).bar
        XCTAssertEqual(bar, SuggestionBarComposer.composeRevert("teh"))
        let revert = session.choiceEdit(try XCTUnwrap(bar.primary), textBeforeCursor: deleted)
        XCTAssertEqual(String(deleted.dropLast(revert.deleteCount)) + revert.insertText, "teh ")

        XCTAssertNil(try spaceCorrection(of: "teh", session: PredictiveTypingSession(language: .english, memory: memory, now: { self.start })))
        let restarted = PredictiveTypingSession(language: .english, memory: TypingMemory(saved: memory.saved), now: { self.start })
        XCTAssertEqual(try spaceCorrection(of: "teh", session: restarted), correction)
    }

    /// Deleting the space after a correction leaves the correction and holds nothing back, as on
    /// the system keyboard, so "i" keeps becoming "I".
    func testDeletingTheSpaceAfterACorrectionKeepsIt() throws {
        let memory = TypingMemory()
        let session = PredictiveTypingSession(language: .english, memory: memory, now: { self.start })
        let correction = try XCTUnwrap(try spaceCorrection(of: "so i", session: session))
        let deleted = try correctedAndSeparatorDeleted("so i", session: session)
        XCTAssertEqual(deleted, "so " + correction)

        XCTAssertEqual(try spaceCorrection(of: "so i", session: PredictiveTypingSession(language: .english, memory: memory, now: { self.start })), correction)
    }

    func testKeptTypedWordStaysOffAfterARestartUntilChosen() throws {
        let memory = TypingMemory()
        let session = PredictiveTypingSession(language: .english, memory: memory, now: { self.start })
        let bar = try result(for: "teh", session: session)
        let correction = try XCTUnwrap(bar.autocorrection)
        _ = session.choiceEdit(SuggestionBar.Item(text: "teh", kind: .typed), textBeforeCursor: "teh", result: bar)

        let restarted = TypingMemory(saved: memory.saved)
        let later = PredictiveTypingSession(language: .english, memory: restarted, now: { self.start.addingTimeInterval(60) })
        XCTAssertNil(try spaceCorrection(of: "teh", session: later))
        _ = later.choiceEdit(SuggestionBar.Item(text: correction, kind: .suggestion), textBeforeCursor: "teh")
        XCTAssertEqual(try spaceCorrection(of: "teh", session: later), correction)
    }

    /// Keeping an entry typed in other capitals holds the entry's own way of writing it back, and
    /// out of the bar; forgetting that it was turned down lets it apply again, while the keyboard
    /// runs and after a restart.
    func testForgettingATurnedDownEntryCorrectionLetsItApplyAgain() throws {
        let entry = "KeyVox"
        let typed = entry.lowercased()
        try computer.updateVocabulary(PersonalVocabulary(words: [entry], textReplacements: []))
        let memory = TypingMemory()
        let session = PredictiveTypingSession(language: .english, memory: memory, now: { self.start })
        let bar = try result(for: typed, session: session)
        XCTAssertEqual(bar.autocorrection, entry)
        _ = session.choiceEdit(SuggestionBar.Item(text: typed, kind: .typed), textBeforeCursor: typed, result: bar)

        let restarted = TypingMemory(saved: memory.saved)
        let later = PredictiveTypingSession(language: .english, memory: restarted, now: { self.start.addingTimeInterval(60) })
        let held = try result(for: typed, session: later)
        XCTAssertNil(held.autocorrection)
        XCTAssertFalse([held.bar.leading, held.bar.primary, held.bar.trailing].contains { $0?.text == entry })
        XCTAssertNil(try spaceCorrection(of: typed, session: session))
        XCTAssertTrue(memory.forgetRejection(of: entry, typed: typed))
        XCTAssertEqual(try spaceCorrection(of: typed, session: session), entry)
        XCTAssertTrue(restarted.forgetRejection(of: entry, typed: typed))
        XCTAssertEqual(try spaceCorrection(of: typed, session: later), entry)
        XCTAssertEqual(
            try spaceCorrection(of: typed, session: PredictiveTypingSession(language: .english, memory: TypingMemory(saved: restarted.saved))),
            entry
        )
        XCTAssertFalse(restarted.forgetRejection(of: entry, typed: typed), "nothing is left to forget")
    }

    func testCorrectionWaitingWithoutAutocorrectionIsNotTurnedDown() throws {
        let memory = TypingMemory()
        let session = PredictiveTypingSession(language: .english, memory: memory, now: { self.start })
        let bar = try result(for: "teh", session: session)
        _ = session.choiceEdit(
            SuggestionBar.Item(text: "teh", kind: .typed),
            textBeforeCursor: "teh",
            result: bar,
            allowsAutocorrection: false
        )
        XCTAssertNotNil(try spaceCorrection(of: "teh", session: session))
    }

    func testUnknownWordKeptAsTypedIsLearnedOnItsSecondUseAsWritten() {
        let memory = TypingMemory()
        let session = PredictiveTypingSession(language: .english, memory: memory, now: { self.start })
        for (use, text) in ["Zorbix", "it is zorbix"].enumerated() {
            XCTAssertFalse(memory.learnedWords.contains("zorbix"), "before use \(use + 1)")
            _ = session.wordBoundaryEdit(separator: " ", textBeforeCursor: text, result: unknownWordResult(for: text, session: session))
        }
        XCTAssertTrue(memory.learnedWords.contains("zorbix"))
        XCTAssertEqual(memory.learnedWords.uses["zorbix"]?.firstForm, "Zorbix", "a capital that starts a sentence is kept")
        XCTAssertEqual(memory.learnedWords.uses["zorbix"]?.previousWords, [ContextLanguageScorer.sentenceStart: 1, "is": 1])
    }

    func testKnownWordsAreNotCounted() throws {
        let memory = TypingMemory()
        let session = PredictiveTypingSession(language: .english, memory: memory, now: { self.start })
        for _ in 0..<LearnedWords.usesToLearn {
            _ = session.wordBoundaryEdit(separator: " ", textBeforeCursor: "the dogs", result: try result(for: "the dogs", session: session))
        }
        XCTAssertTrue(memory.learnedWords.uses.isEmpty)
        XCTAssertTrue(memory.learnedCapitals.uses.isEmpty)
    }

    func testDictionaryWordWrittenWithCapitalsWithinASentenceTeachesItsCapitals() throws {
        let memory = TypingMemory()
        let session = PredictiveTypingSession(language: .english, memory: memory, now: { self.start })
        let atStart = try result(for: "Rose", session: session)
        XCTAssertEqual(atStart.typedWordKind, .dictionaryWord)
        _ = session.wordBoundaryEdit(separator: " ", textBeforeCursor: "Rose", result: atStart)
        XCTAssertNil(memory.learnedCapitals.form(of: "rose"), "a capital that only starts a sentence teaches nothing")
        _ = session.wordBoundaryEdit(separator: " ", textBeforeCursor: "I met Rose", result: try result(for: "I met Rose", session: session))
        XCTAssertEqual(memory.learnedCapitals.form(of: "rose"), "Rose")
    }

    func testKnownNameTheDictionaryHasAsAnEverydayWordStillTeachesItsCapitals() throws {
        try computer.updateVocabulary(PersonalVocabulary(words: [], knownNames: ["Rose"], textReplacements: []))
        let memory = TypingMemory()
        let session = PredictiveTypingSession(language: .english, memory: memory, now: { self.start })
        let named = try result(for: "I met Rose", session: session)
        XCTAssertEqual(named.typedWordKind, .dictionaryWord)
        _ = session.wordBoundaryEdit(separator: " ", textBeforeCursor: "I met Rose", result: named)
        XCTAssertEqual(memory.learnedCapitals.form(of: "rose"), "Rose")
    }

    private func result(for text: String, session: PredictiveTypingSession) throws -> PredictionResult {
        try computer.compute(session.request(textBeforeCursor: text))
    }

    /// What space would insert for the last word of `text`.
    private func spaceCorrection(of text: String, session: PredictiveTypingSession) throws -> String? {
        try result(for: text, session: session).autocorrection
    }

    /// Types space after `text`, which autocorrects its last word, then deletes the space.
    private func correctedAndSeparatorDeleted(_ text: String, session: PredictiveTypingSession) throws -> String {
        let space = session.wordBoundaryEdit(separator: " ", textBeforeCursor: text, result: try result(for: text, session: session))
        let corrected = String(text.dropLast(space.deleteCount)) + space.insertText
        session.textDidChange(textBeforeCursor: corrected)
        let deleted = String(corrected.dropLast())
        session.textDidChange(textBeforeCursor: deleted)
        return deleted
    }

    /// A result for a word the keyboard does not know and leaves as typed.
    private func unknownWordResult(for text: String, session: PredictiveTypingSession) -> PredictionResult {
        let request = session.request(textBeforeCursor: text)
        return PredictionResult(
            request: request,
            bar: SuggestionBarComposer.compose(typedWord: request.currentWord, autocorrection: nil, rankedWords: []),
            autocorrection: nil,
            typedWordKind: .unknown
        )
    }
}
