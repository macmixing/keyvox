import CoreGraphics
import Foundation
import KeyVoxPredictiveKeyboard
import Testing
@testable import KeyVox_iOS

/// The engines every keyboard of the process shares: what they were handed stays until something it is
/// made from changes, and they work with the keys of whichever keyboard is typed on.
@MainActor
struct KeyboardPredictionEnginesTests {
    private typealias LexiconEntry = KeyboardVocabularySources.LexiconEntry

    private static let entries = ["Aba", "Beb", "Cic", "Dod"].map { LexiconEntry(userInput: $0, documentText: $0) }

    @Test func theSameSourcesInAnyOrderAreHandedOverOnce() {
        let engines = KeyboardPredictionEngines(language: KeyboardTypingLanguage.current)
        let first = makeCoordinator(engines: engines)
        first.updateVocabulary {
            $0.dictionaryPhrases = ["Zorblat"]
            $0.lexiconEntries = Set(Self.entries)
        }
        let number = engines.vocabularyNumber

        // The next appearance of the keyboard reads the same dictionary and names again.
        let second = makeCoordinator(engines: engines)
        second.updateVocabulary { $0.dictionaryPhrases = ["Zorblat"] }
        second.updateVocabulary { $0.lexiconEntries = Set(Self.entries.reversed()) }

        #expect(engines.vocabularyNumber == number)
        #expect(second.userVocabulary.contains("zorblat"))
    }

    @Test(arguments: [
        { $0.dictionaryPhrases = ["ZORBLAT"] },
        { $0.dictionaryPhrases = ["Zorblat", "Quux"] },
        { $0.dictionaryPhrases = [] },
        { $0.dictionaryPhrases = ["Zorblat\u{0301}"] },
        { $0.lexiconEntries.insert(LexiconEntry(userInput: "Ene", documentText: "Ene")) },
        { $0.lexiconEntries.remove(entries[0]) },
        { $0.lexiconEntries.insert(LexiconEntry(userInput: "aba", documentText: "Ene")) },
        { $0.typingLanguages = ["xx"] },
    ] as [@Sendable (inout KeyboardVocabularySources) -> Void])
    func anyChangedSourceIsHandedOver(change: @Sendable (inout KeyboardVocabularySources) -> Void) {
        let engines = KeyboardPredictionEngines(language: KeyboardTypingLanguage.current)
        engines.updateVocabulary {
            $0.dictionaryPhrases = ["Zorblat"]
            $0.lexiconEntries = Set(Self.entries)
        }
        let number = engines.vocabularyNumber

        engines.updateVocabulary(change)

        #expect(engines.vocabularyNumber == number + 1)
    }

    @Test func spellingsThatOnlyLookTheSameAreAChange() {
        var composed = KeyboardVocabularySources()
        composed.dictionaryPhrases = ["\u{00E9}"]
        var decomposed = composed
        decomposed.dictionaryPhrases = ["e\u{0301}"]

        #expect(composed != decomposed)

        composed = KeyboardVocabularySources(lexiconEntries: [LexiconEntry(userInput: "\u{00E9}", documentText: "\u{00E9}")])
        decomposed = KeyboardVocabularySources(lexiconEntries: [LexiconEntry(userInput: "e\u{0301}", documentText: "e\u{0301}")])

        #expect(composed != decomposed)
    }

    @Test func theNextKeyboardTypesWithTheEngineAlreadyLoaded() throws {
        let engines = KeyboardPredictionEngines(language: KeyboardTypingLanguage.current)
        makeCoordinator(engines: engines).prepare()
        let loaded = try #require(engines.suggestions.queue.sync { engines.suggestions.resolvedComputer() })

        makeCoordinator(engines: engines).prepare()

        #expect(engines.suggestions.queue.sync { engines.suggestions.resolvedComputer() } === loaded)
    }

    /// Keyboards in two apps are open at once, with their keys in different places.
    @Test func eachKeyboardSwipesOnItsOwnKeys() throws {
        let engines = KeyboardPredictionEngines(language: KeyboardTypingLanguage.current)
        let word = "the"
        let path = try KeyboardSwipeTestPath.through(word)
        let mirroredKeys = KeyboardSwipeTestPath.letterKeys.map { key in
            KeyboardCharacterKeyGeometry(
                character: key.character,
                frame: key.frame.offsetBy(dx: KeyboardSwipeTestPath.keyboardSize.width - 2 * key.frame.midX, dy: 0)
            )
        }
        let first = makeCoordinator(engines: engines)
        first.updateGeometry(KeyboardSwipeTestPath.letterKeys, keyboardSize: KeyboardSwipeTestPath.keyboardSize)
        let second = makeCoordinator(engines: engines)
        second.updateGeometry(mirroredKeys, keyboardSize: KeyboardSwipeTestPath.keyboardSize)

        let swiped = [first, second, first].map { swipedText(path, on: $0) }

        #expect(swiped[0]?.contains(word) == true)
        #expect(swiped[1] != swiped[0])
        #expect(swiped[2] == swiped[0])
    }

    private func makeCoordinator(engines: KeyboardPredictionEngines) -> KeyboardPredictionCoordinator {
        KeyboardPredictionCoordinator(
            memory: TypingMemory(),
            engines: engines,
            textBeforeCursor: { "I am " },
            selectedText: { nil },
            textAfterCursor: { nil },
            documentIdentifier: { nil }
        )
    }

    private func swipedText(_ path: [SwipeTouchSample], on coordinator: KeyboardPredictionCoordinator) -> String? {
        var text: String?
        coordinator.reset()
        coordinator.decodeSwipe(path, wordCase: .asSpelled) { text = $0.insertText }
        coordinator.finishPendingSwipe()
        return text
    }
}
