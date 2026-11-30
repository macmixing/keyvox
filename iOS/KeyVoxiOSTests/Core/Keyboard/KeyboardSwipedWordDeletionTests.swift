import Testing
@testable import KeyVox_iOS

/// Delete pressed right after a swipe deletes the swiped word whole and keeps the space put before
/// it, as on the system keyboard; once anything else happens first, delete deletes one character.
@MainActor
struct KeyboardSwipedWordDeletionTests {
    private static let first = "hello"
    private static let second = "there"
    private static let twoWords = first + " " + second

    private func keyboardWithTwoSwipedWords() throws -> KeyboardSwipeTestKeyboard {
        let keyboard = KeyboardSwipeTestKeyboard()
        try keyboard.swipe(Self.first)
        try keyboard.swipe(Self.second)
        #expect(keyboard.text == Self.twoWords)
        return keyboard
    }

    @Test func deleteRightAfterASwipeDeletesTheWordAndKeepsTheSpaceBeforeIt() throws {
        let keyboard = try keyboardWithTwoSwipedWords()
        keyboard.pressDelete()
        #expect(keyboard.text == Self.first + " ")
    }

    @Test func theNextDeleteDeletesOneCharacter() throws {
        let keyboard = try keyboardWithTwoSwipedWords()
        keyboard.pressDelete()
        keyboard.pressDelete()
        #expect(keyboard.text == Self.first)
    }

    @Test func aWordSwipedAtTheStartOfTheTextIsDeletedWhole() throws {
        let keyboard = KeyboardSwipeTestKeyboard()
        try keyboard.swipe(Self.first)
        keyboard.pressDelete()
        #expect(keyboard.text.isEmpty)
    }

    @Test func aWordSwipedBeforeAnotherWordGoesWithTheSpaceAfterIt() throws {
        let keyboard = KeyboardSwipeTestKeyboard(text: Self.first + " " + Self.first, cursorBefore: Self.first)
        try keyboard.swipe(Self.second)
        #expect(keyboard.text == Self.twoWords + " " + Self.first)
        keyboard.pressDelete()
        #expect(keyboard.text == Self.first + " " + Self.first)
    }

    @Test func aLetterTypedFirstLeavesDeleteDeletingOneCharacter() throws {
        let keyboard = try keyboardWithTwoSwipedWords()
        keyboard.tapLetter(String(Self.first.prefix(1)))
        keyboard.pressDelete()
        #expect(keyboard.text == Self.twoWords + " ")
    }

    @Test func aSpaceFirstLeavesDeleteDeletingOneCharacter() throws {
        let keyboard = try keyboardWithTwoSwipedWords()
        keyboard.tapSpace()
        keyboard.pressDelete()
        #expect(keyboard.text == Self.twoWords)
    }

    @Test func anotherKeyFirstLeavesDeleteDeletingOneCharacter() throws {
        let keyboard = try keyboardWithTwoSwipedWords()
        keyboard.pressKeyThatEditsNothing()
        keyboard.pressDelete()
        #expect(keyboard.text == String(Self.twoWords.dropLast()))
    }

    @Test func pickingASuggestionFirstLeavesDeleteDeletingOneCharacter() throws {
        let keyboard = try keyboardWithTwoSwipedWords()
        keyboard.pickSuggestion(Self.second)
        #expect(keyboard.text == Self.twoWords + " ")
        keyboard.pressDelete()
        #expect(keyboard.text == Self.twoWords)
    }

    @Test func movingTheCursorAwayAndBackFirstLeavesDeleteDeletingOneCharacter() throws {
        let keyboard = try keyboardWithTwoSwipedWords()
        keyboard.moveCursor(by: -1)
        keyboard.moveCursor(by: 1)
        keyboard.pressDelete()
        #expect(keyboard.text == String(Self.twoWords.dropLast()))
    }

    @Test func theKeyboardClosingFirstLeavesDeleteDeletingOneCharacter() throws {
        let keyboard = try keyboardWithTwoSwipedWords()
        keyboard.closeAndReopen()
        keyboard.pressDelete()
        #expect(keyboard.text == String(Self.twoWords.dropLast()))
    }

    /// A word whose whole-word delete ended still spaces the next swiped word from it.
    @Test func anotherKeyFirstKeepsTheNextSwipeSpaced() throws {
        let keyboard = KeyboardSwipeTestKeyboard()
        try keyboard.swipe(Self.first)
        keyboard.pressKeyThatEditsNothing()
        try keyboard.swipe(Self.second)
        #expect(keyboard.text == Self.twoWords)
    }
}
