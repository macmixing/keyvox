import Foundation
import KeyVoxPredictiveKeyboard
import Testing
@testable import KeyVox_iOS

/// The user's vocabulary is handed to a keyboard's engines only when something it is made from changes.
@MainActor
struct KeyboardPredictionEnginesTests {
    private typealias LexiconEntry = KeyboardVocabularySources.LexiconEntry

    private nonisolated static let entries = ["Aba", "Beb", "Cic", "Dod"].map { LexiconEntry(userInput: $0, documentText: $0) }

    @Test func theSameSourcesInAnyOrderAreHandedOverOnce() {
        let engines = makeEngines()

        #expect(engines.updateVocabulary { $0.lexiconEntries = Set(Self.entries.reversed()) } == false)
        #expect(engines.updateVocabulary { $0.dictionaryPhrases = ["Zorblat"] } == false)
        #expect(engines.vocabulary.contains("zorblat"))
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
        let handedOver = makeEngines().updateVocabulary(change)

        #expect(handedOver)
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

    private func makeEngines() -> KeyboardPredictionEngines {
        let engines = KeyboardPredictionEngines(language: KeyboardTypingLanguage.current)
        _ = engines.updateVocabulary {
            $0.dictionaryPhrases = ["Zorblat"]
            $0.lexiconEntries = Set(Self.entries)
        }
        return engines
    }
}
