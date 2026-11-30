import XCTest
@testable import KeyVoxPredictiveKeyboard

/// Delete pressed right after a swipe deletes the swiped word whole, keeping the space put before
/// it, as on the system keyboard; anything else done first leaves delete deleting as usual.
final class SwipedWordDeletionTests: XCTestCase {
    private let session = PredictiveTypingSession(language: .english)
    private let first = "hello"
    private let second = "world"

    /// Swipes `first`, then `second`, which goes in after a space, and returns the text.
    private func swipeTwoWords() -> String {
        _ = session.swipeEdit(word: first, textBeforeCursor: "")
        session.textDidChange(textBeforeCursor: first)
        let edit = session.swipeEdit(word: second, textBeforeCursor: first)
        let text = first + edit.insertText
        session.textDidChange(textBeforeCursor: text)
        return text
    }

    func testDeleteRightAfterASwipeDeletesTheWordAndKeepsTheSpaceBeforeIt() {
        let text = swipeTwoWords()
        XCTAssertEqual(text, first + " " + second)
        XCTAssertEqual(
            session.swipedWordDeleteEdit(textBeforeCursor: text),
            TextEdit(deleteCount: second.count, insertText: "")
        )
    }

    func testAWordSwipedAtTheStartOfTheTextIsDeletedWhole() {
        let edit = session.swipeEdit(word: first, textBeforeCursor: "")
        session.textDidChange(textBeforeCursor: edit.insertText)
        XCTAssertEqual(
            session.swipedWordDeleteEdit(textBeforeCursor: edit.insertText),
            TextEdit(deleteCount: first.count, insertText: "")
        )
    }

    /// A word swiped right before another word goes with the space the swipe put after it.
    func testAWordSwipedBeforeAnotherWordGoesWithTheSpaceAfterIt() {
        let edit = session.swipeEdit(word: second, textBeforeCursor: first + " ", textAfterCursor: first)
        XCTAssertEqual(edit.insertText, second + " ")
        let text = first + " " + edit.insertText
        session.textDidChange(textBeforeCursor: text, textAfterCursor: first)
        XCTAssertEqual(
            session.swipedWordDeleteEdit(textBeforeCursor: text),
            TextEdit(deleteCount: edit.insertText.count, insertText: "")
        )
    }

    func testTheNextDeleteDeletesAsUsual() throws {
        let text = swipeTwoWords()
        let edit = try XCTUnwrap(session.swipedWordDeleteEdit(textBeforeCursor: text))
        let remaining = String(text.dropLast(edit.deleteCount))
        session.textDidChange(textBeforeCursor: remaining)
        XCTAssertNil(session.swipedWordDeleteEdit(textBeforeCursor: remaining))
        XCTAssertFalse(session.endsWithSwipedWord(textBeforeCursor: remaining))
    }

    /// Asking once ends the whole-word delete, even when the word could not be deleted.
    func testAskingEndsTheWholeWordDelete() {
        let text = swipeTwoWords()
        XCTAssertNil(session.swipedWordDeleteEdit(textBeforeCursor: text, selectedText: second))
        XCTAssertNil(session.swipedWordDeleteEdit(textBeforeCursor: text))
    }

    func testEndingTheWholeWordDeleteKeepsTheSwipedWordsSpacing() {
        let text = swipeTwoWords()
        session.endSwipedWordDeletion()
        XCTAssertNil(session.swipedWordDeleteEdit(textBeforeCursor: text))
        XCTAssertTrue(session.endsWithSwipedWord(textBeforeCursor: text))
        XCTAssertEqual(session.swipeEdit(word: first, textBeforeCursor: text).insertText, " " + first)
    }

    func testTypingALetterFirstLeavesDeleteAsUsual() {
        let text = swipeTwoWords()
        let edit = session.swipedWordLetterEdit(letter: "a", textBeforeCursor: text)
        let typed = text + (edit?.insertText ?? "")
        session.recordTap(at: .zero, textBeforeCursor: typed)
        session.textDidChange(textBeforeCursor: typed)
        XCTAssertNil(session.swipedWordDeleteEdit(textBeforeCursor: typed))
    }

    func testASpaceFirstLeavesDeleteAsUsual() {
        let text = swipeTwoWords()
        let edit = session.wordBoundaryEdit(separator: " ", textBeforeCursor: text, result: nil)
        session.textDidChange(textBeforeCursor: text + edit.insertText)
        XCTAssertNil(session.swipedWordDeleteEdit(textBeforeCursor: text + edit.insertText))
    }

    func testPickingASuggestionFirstLeavesDeleteAsUsual() {
        let text = swipeTwoWords()
        _ = session.choiceEdit(SuggestionBar.Item(text: second, kind: .suggestion), textBeforeCursor: text)
        XCTAssertNil(session.swipedWordDeleteEdit(textBeforeCursor: text))
    }

    func testMovingTheCursorOrTheFieldFirstLeavesDeleteAsUsual() {
        let text = swipeTwoWords()
        session.forgetSwipedWord()
        XCTAssertNil(session.swipedWordDeleteEdit(textBeforeCursor: text))
    }

    func testANewFieldLeavesDeleteAsUsual() {
        let text = swipeTwoWords()
        session.reset()
        XCTAssertNil(session.swipedWordDeleteEdit(textBeforeCursor: text))
    }

    /// The text before the cursor read as the press comes must still end with the swiped word.
    func testTextNoLongerEndingWithTheWordLeavesDeleteAsUsual() {
        _ = swipeTwoWords()
        XCTAssertNil(session.swipedWordDeleteEdit(textBeforeCursor: first))
    }

    /// Only the newest swipe's word goes whole.
    func testOnlyTheLastSwipedWordIsDeletedWhole() throws {
        let text = swipeTwoWords()
        let edit = try XCTUnwrap(session.swipedWordDeleteEdit(textBeforeCursor: text))
        let remaining = String(text.dropLast(edit.deleteCount))
        let trimmed = String(remaining.dropLast())
        session.textDidChange(textBeforeCursor: remaining)
        session.textDidChange(textBeforeCursor: trimmed)
        XCTAssertEqual(trimmed, first)
        XCTAssertNil(session.swipedWordDeleteEdit(textBeforeCursor: trimmed))
    }
}
