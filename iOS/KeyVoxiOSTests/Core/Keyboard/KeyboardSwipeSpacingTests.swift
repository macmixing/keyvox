import CoreGraphics
import Foundation
import KeyVoxPredictiveKeyboard
import Testing
@testable import KeyVox_iOS

/// Spacing around swiped words, as measured on the system keyboard: a swiped word goes in with no space after it, one space tapped after it is a plain space, and a word
/// swiped or a letter tapped right after it goes in after a space.
@MainActor
struct KeyboardSwipeSpacingTests {
    @Test func aSwipedWordGoesInWithNoSpaceAfterIt() throws {
        let keyboard = KeyboardSwipeTestKeyboard()
        try keyboard.swipe("hello")
        #expect(keyboard.text == "hello")
    }

    @Test func oneSpaceAfterASwipedWordIsAPlainSpace() throws {
        let keyboard = KeyboardSwipeTestKeyboard()
        try keyboard.swipe("hello")
        keyboard.tapSpace()
        #expect(keyboard.text == "hello ")
    }

    @Test func oneSpaceAfterAWordSwipedBeforeAnotherWordIsAPlainSpace() throws {
        let keyboard = KeyboardSwipeTestKeyboard(text: "a dog", cursorBefore: "dog")
        try keyboard.swipe("big")
        #expect(keyboard.text == "a big dog")
        keyboard.tapSpace()
        #expect(keyboard.text == "a big  dog")
    }

    @Test func aWordSwipedRightAfterASwipedWordGoesInAfterASpace() throws {
        let keyboard = KeyboardSwipeTestKeyboard()
        try keyboard.swipe("hello")
        try keyboard.swipe("there")
        #expect(keyboard.text == "hello there")
    }

    @Test func aSwipeGetsNoSpaceOfItsOwnAfterASpace() throws {
        let typed = KeyboardSwipeTestKeyboard(text: "hello ")
        try typed.swipe("there")
        #expect(typed.text == "hello there")

        let swiped = KeyboardSwipeTestKeyboard()
        try swiped.swipe("hello")
        swiped.tapSpace()
        try swiped.swipe("there")
        #expect(swiped.text == "hello there")
    }

    @Test func twoSpacesTypedAfterASwipedWordStillTypeAPeriod() throws {
        let keyboard = KeyboardSwipeTestKeyboard()
        try keyboard.swipe("hello")
        keyboard.tapSpace()
        keyboard.tapSpace()
        #expect(keyboard.text == "hello. ")
    }

    @Test func aLetterTappedAfterASwipedWordGoesInAfterASpaceInItsOwnCase() throws {
        let keyboard = KeyboardSwipeTestKeyboard()
        try keyboard.swipe("there", wordCase: .capitalized)
        #expect(keyboard.text == "There")
        keyboard.tapLetter("i")
        #expect(keyboard.text == "There i")
        #expect(keyboard.hasTypedWordInProgress)
    }

    @Test func aLetterTappedAfterATypedWordGoesInWithNoSpace() {
        let keyboard = KeyboardSwipeTestKeyboard()
        keyboard.tapLetter("I")
        keyboard.tapLetter("f")
        keyboard.tapLetter("i")
        #expect(keyboard.text == "Ifi")
    }

    @Test func aLetterTappedAfterASwipedWordStartsTheNextWord() throws {
        let keyboard = KeyboardSwipeTestKeyboard()
        try keyboard.swipe("hello", wordCase: .capitalized)
        keyboard.tapLetter("t")
        #expect(keyboard.text == "Hello t")
        keyboard.tapLetter("h")
        #expect(keyboard.text == "Hello th")
    }

    @Test func aLetterTappedAfterAWordSwipedBeforeAnotherWordGetsNoSecondSpace() throws {
        let keyboard = KeyboardSwipeTestKeyboard(text: "a dog", cursorBefore: "dog")
        try keyboard.swipe("big")
        keyboard.tapLetter("r")
        #expect(keyboard.text == "a big rdog")
    }

    @Test func movingTheCursorToTheSameWordEndsTheSwipedWord() throws {
        let keyboard = KeyboardSwipeTestKeyboard(text: "hello ")
        try keyboard.swipe("hello")
        #expect(keyboard.text == "hello hello")
        #expect(keyboard.hasTypedWordInProgress == false)
        keyboard.moveCursor(by: -" hello".count)
        #expect(keyboard.hasTypedWordInProgress)
    }

    @Test func anotherFieldEndingWithTheSameWordEndsTheSwipedWord() throws {
        let keyboard = KeyboardSwipeTestKeyboard()
        try keyboard.swipe("hello")
        #expect(keyboard.hasTypedWordInProgress == false)
        keyboard.switchToAnotherFieldWithTheSameText()
        #expect(keyboard.hasTypedWordInProgress)
    }
}
