import XCTest
@testable import KeyVoxLocalInference

final class SourceTextDraftTests: XCTestCase {
    /// Tokens above 100 are marks, the others are words.
    private func draft(_ source: [Int32]) -> SourceTextDraft {
        SourceTextDraft(source: source) { $0 < 100 }
    }

    func testFollowsTheSourceAcrossLeftOutAndReplacedTokens() {
        var draft = draft([1, 2, 3, 4, 5, 6])

        draft.record(1)
        XCTAssertEqual(draft.guesses(limit: 2).map(\.token), [2, 3])
        draft.record(3)
        XCTAssertEqual(draft.guesses(limit: 9).map(\.token), [4, 5, 6])
        draft.record(90)
        XCTAssertTrue(draft.isAwayFromSource)
        XCTAssertEqual(draft.guesses(limit: 9).map(\.token), [5, 6])
        draft.record(6)
        XCTAssertTrue(draft.guesses(limit: 9).isEmpty)
        XCTAssertTrue(draft.guesses(limit: -1).isEmpty)
    }

    func testFindsItsPlaceAgainAfterTheReplyMoves() {
        var draft = draft((1...40).map(Int32.init))

        draft.record(30)
        XCTAssertTrue(draft.isAwayFromSource)
        draft.record(31)
        XCTAssertEqual(draft.guesses(limit: 2).map(\.token), [32, 33])
        draft.record(10)
        draft.record(11)
        XCTAssertEqual(draft.guesses(limit: 2).map(\.token), [12, 13])
    }

    func testGuessesWhatTheModelWantedInPlaceOfEarlierGuesses() {
        var draft = draft([1, 2, 3, 4])
        let guesses = draft.guesses(limit: 9)

        draft.learn(101, inPlaceOf: guesses[1])
        draft.learn(80, inPlaceOf: guesses[2])

        // An added mark keeps the word after it, and a word takes the word's place.
        XCTAssertEqual(draft.guesses(limit: 9).map(\.token), [1, 101, 2, 80, 4])
        draft.record(1)
        draft.record(101)
        XCTAssertEqual(draft.guesses(limit: 9).map(\.token), [2, 80, 4])
    }

    func testEmptySourceNeverGuesses() {
        var draft = draft([])

        draft.record(1)
        draft.record(1)
        XCTAssertTrue(draft.guesses(limit: 9).isEmpty)
    }
}
