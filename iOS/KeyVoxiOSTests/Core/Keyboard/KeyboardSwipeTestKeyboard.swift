import CoreGraphics
import Foundation
import KeyVoxPredictiveKeyboard
@testable import KeyVox_iOS

/// The keyboard's swipe, space, letter, and delete paths over a field: a swipe ends a typed word in
/// progress, then its word goes in through the prediction coordinator; space goes in through the
/// word boundary the keyboard applies itself, or the text input controller's space key, double-space
/// period included, when the regular path types it; delete pressed right after a swipe deletes the
/// swiped word through the coordinator, or else through the text input controller's delete key.
/// Every key but delete ends the whole-word delete, as the keyboard does.
@MainActor
final class KeyboardSwipeTestKeyboard {
    private let document: KeyboardSwipeTestDocumentProxy
    private let coordinator: KeyboardPredictionCoordinator
    private let input: KeyboardTextInputController

    var text: String { document.text }
    var hasTypedWordInProgress: Bool { coordinator.hasTypedWordInProgress() }

    init(text: String = "", cursorBefore followingText: String = "") {
        let document = KeyboardSwipeTestDocumentProxy(text: text, cursorBefore: followingText)
        let coordinator = KeyboardPredictionCoordinator(
            memory: TypingMemory(),
            textBeforeCursor: { document.documentContextBeforeInput },
            selectedText: { document.selectedText },
            textAfterCursor: { document.documentContextAfterInput },
            documentIdentifier: { document.identifier }
        )
        coordinator.updateGeometry(KeyboardSwipeTestPath.letterKeys, keyboardSize: KeyboardSwipeTestPath.keyboardSize)
        coordinator.reset()
        self.document = document
        self.coordinator = coordinator
        input = KeyboardTextInputController(
            documentProxy: document,
            emitKeypress: {},
            willEdit: { coordinator.finishPendingSwipe() },
            didEdit: { coordinator.textWasEdited() }
        )
    }

    func swipe(_ word: String, wordCase: SwipeWordCase = .asSpelled) throws {
        coordinator.endSwipedWordDeletion()
        if coordinator.hasTypedWordInProgress() {
            input.apply(coordinator.wordBoundaryEdit(separator: " ", allowsAutocorrection: true))
            coordinator.textDidChange()
        }
        coordinator.decodeSwipe(try KeyboardSwipeTestPath.through(word), wordCase: wordCase) { [input, coordinator] edit in
            input.apply(edit)
            coordinator.textDidChange()
        }
        coordinator.finishPendingSwipe()
    }

    func tapSpace() {
        coordinator.endSwipedWordDeletion()
        if let edit = coordinator.appliedWordBoundaryEdit(separator: " ", allowsAutocorrection: true) {
            input.apply(edit)
        } else {
            var symbolPage = KeyboardSymbolPage.letters
            input.handleKeyActivation(.space, symbolPage: &symbolPage)
        }
        coordinator.textDidChange()
    }

    /// Taps a letter key: after a word just swiped in, the space and letter the coordinator gives,
    /// otherwise the text input controller's letter key; then its tap is recorded.
    func tapLetter(_ letter: String) {
        coordinator.endSwipedWordDeletion()
        if let edit = coordinator.swipedWordLetterEdit(letter: letter) {
            input.apply(edit)
        } else {
            var symbolPage = KeyboardSymbolPage.letters
            input.handleKeyActivation(.character(letter), symbolPage: &symbolPage)
        }
        coordinator.recordTap(at: .zero)
        coordinator.textDidChange()
    }

    /// Presses delete once: right after a swipe, the coordinator's whole-word delete, otherwise the
    /// text input controller's delete key.
    func pressDelete() {
        if let edit = coordinator.swipedWordDeleteEdit() {
            input.apply(edit)
        } else {
            var symbolPage = KeyboardSymbolPage.letters
            input.handleKeyActivation(.delete, symbolPage: &symbolPage)
        }
        coordinator.textDidChange()
    }

    /// Presses a key that does not edit the text, such as shift.
    func pressKeyThatEditsNothing() {
        coordinator.endSwipedWordDeletion()
    }

    /// Taps `word` in the suggestion bar.
    func pickSuggestion(_ word: String) {
        input.apply(coordinator.choiceEdit(SuggestionBar.Item(text: word, kind: .suggestion), allowsAutocorrection: true))
        coordinator.textDidChange()
    }

    /// Moves the cursor as the host would, reporting the change.
    func moveCursor(by offset: Int) {
        document.adjustTextPosition(byCharacterOffset: offset)
        coordinator.textDidChange()
    }

    /// The keyboard goes away and comes back to the same field.
    func closeAndReopen() {
        coordinator.leaveField()
        coordinator.reset()
    }

    /// Another field of the same kind takes the keyboard with the same text around the cursor.
    func switchToAnotherFieldWithTheSameText() {
        document.identifier = UUID()
        coordinator.textDidChange()
    }
}

/// A field's text with a cursor in it.
final class KeyboardSwipeTestDocumentProxy: KeyboardTextDocumentProxying {
    private(set) var text: String
    private var cursor: String.Index
    var identifier = UUID()

    init(text: String, cursorBefore followingText: String) {
        self.text = text
        cursor = text.index(text.endIndex, offsetBy: -followingText.count)
    }

    var documentContextBeforeInput: String? { String(text[..<cursor]) }
    var documentContextAfterInput: String? { String(text[cursor...]) }
    var hasText: Bool { text.isEmpty == false }
    var selectedText: String? { nil }

    func insertText(_ inserted: String) {
        let offset = text.distance(from: text.startIndex, to: cursor) + inserted.count
        text.insert(contentsOf: inserted, at: cursor)
        cursor = text.index(text.startIndex, offsetBy: offset)
    }

    func deleteBackward() {
        guard cursor > text.startIndex else { return }
        let offset = text.distance(from: text.startIndex, to: cursor) - 1
        text.remove(at: text.index(before: cursor))
        cursor = text.index(text.startIndex, offsetBy: offset)
    }

    func adjustTextPosition(byCharacterOffset offset: Int) {
        let position = min(max(0, text.distance(from: text.startIndex, to: cursor) + offset), text.count)
        cursor = text.index(text.startIndex, offsetBy: position)
    }
}
