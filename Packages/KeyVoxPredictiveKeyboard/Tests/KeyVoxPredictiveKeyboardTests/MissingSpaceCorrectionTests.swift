import KeyVoxTypingSimulation
import XCTest
@testable import KeyVoxPredictiveKeyboard

/// A word typed with its space missed, with or without typos in either word, is corrected
/// to the two words on space, both in capitals when typed in capitals, as is one whose space
/// was tapped as the letter beside the space bar; a name the dictionary does not know is left
/// as typed.
final class MissingSpaceCorrectionTests: XCTestCase {
    private var computer: PredictionComputer!

    override func setUpWithError() throws {
        computer = PredictionComputer(engine: try PredictiveEngine(language: .english))
    }

    func testMergedWordsWithTyposInBothWordsSplitAtSentenceStart() throws {
        // "probably" missing a letter, "works" with two letters swapped.
        XCTAssertEqual(try autocorrection(typing: "probalywroks"), "probably works")
    }

    func testMergedWordsWithTyposInBothWordsSplitMidSentence() throws {
        XCTAssertEqual(try autocorrection(typing: "it probalywroks"), "probably works")
    }

    func testMergedWordsWithoutTyposSplit() throws {
        XCTAssertEqual(try autocorrection(typing: "would that i hadmarried"), "had married")
    }

    func testMergedWordsWithTypoInFirstWordSplit() throws {
        XCTAssertEqual(try autocorrection(typing: "her namroften"), "name often")
    }

    func testMergedWordsWithTypoInSecondWordSplit() throws {
        XCTAssertEqual(try autocorrection(typing: "the bicycle is nltfor"), "not for")
    }

    func testMergedWordsTypedInCapitalsSplitIntoTwoWordsInCapitals() throws {
        let typed = "probalywroks"
        let split = try XCTUnwrap(try computer.compute(PredictiveTypingSession(language: .english).request(textBeforeCursor: typed)).autocorrection)
        let request = PredictiveTypingSession(language: .english).request(textBeforeCursor: typed.uppercased())
        XCTAssertEqual(try computer.compute(request).autocorrection, split.uppercased())
    }

    func testUnknownNameTypedExactlyIsNotSplit() throws {
        let corrected = try autocorrection(typing: "i saw isoroku")
        XCTAssertFalse(corrected?.contains(" ") ?? false, "split into \(corrected ?? "")")
    }

    func testLetterTappedForMissedSpaceBesideSpaceBarSplitsMidSentence() throws {
        XCTAssertEqual(try autocorrectionWithSpaceBar(typing: "does not change the word tonthe"), "to the")
    }

    func testLetterTappedForMissedSpaceBesideSpaceBarSplitsAtSentenceStart() throws {
        XCTAssertEqual(try autocorrectionWithSpaceBar(typing: "itvactually"), "it actually")
    }

    func testRecordedTapBesideSpaceBarSplits() throws {
        XCTAssertEqual(
            try autocorrectionWithSpaceBar(typing: "does not change the word tonthe", recordingTaps: true),
            "to the"
        )
    }

    func testRecordedTapFarFromSpaceBarIsNotReadAsSpace() throws {
        XCTAssertNotEqual(
            try autocorrectionWithSpaceBar(typing: "does not change the word tokthe", recordingTaps: true),
            "to the"
        )
    }

    /// The space-bar replacement for the last typed word, lowercased, with each letter
    /// tapped at its key's center.
    private func autocorrection(typing text: String) throws -> String? {
        let request = PredictiveTypingSession(language: .english).request(textBeforeCursor: text)
        return try computer.compute(request).autocorrection?.lowercased()
    }

    /// The same on the KeyVox letter page, with the engine told where the space bar is, as the
    /// keyboard tells it. With `recordingTaps`, the session records a tap at the center of each
    /// letter's key as it is typed, as the keyboard records touches; otherwise the engine aims at
    /// the key centers itself.
    private func autocorrectionWithSpaceBar(typing text: String, recordingTaps: Bool = false) throws -> String? {
        let engine = try PredictiveEngine(language: .english)
        let layout = KeyboardLayoutModel(language: engine.language)
        let computer = PredictionComputer(engine: engine)
        computer.updateKeyboardGeometry(
            layout.predictionGeometry,
            spaceBars: layout.spaceBarFrames,
            keyboardSize: layout.keyboardSize
        )
        let session = PredictiveTypingSession(language: .english)
        if recordingTaps {
            var typed = ""
            for character in text {
                typed.append(character)
                guard let center = layout.center(of: character) else { continue }
                session.recordTap(at: center, textBeforeCursor: typed)
            }
        }
        let request = session.request(textBeforeCursor: text)
        XCTAssertEqual(request.touches.count, recordingTaps ? request.currentWord.count : 0)
        return try computer.compute(request).autocorrection?.lowercased()
    }
}
