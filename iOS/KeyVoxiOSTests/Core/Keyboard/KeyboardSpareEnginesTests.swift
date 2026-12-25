import CoreGraphics
import Foundation
import KeyVoxPredictiveKeyboard
import Testing
@testable import KeyVox_iOS

/// The engines of a keyboard that went off screen go to the next one, which types with nothing of the
/// one before, and keyboards on screen at once never share any.
@MainActor
struct KeyboardSpareEnginesTests {
    private let spare = KeyboardSpareEngines()
    private let language = KeyboardTypingLanguage.current

    @Test func theNextKeyboardTakesTheLoadedEnginesOfTheOneThatIsGone() async throws {
        let engines = await keepNewEngines()
        var keyboard: KeyboardPredictionCoordinator? = makeKeyboard()
        keyboard?.updateVocabulary { $0.dictionaryPhrases = ["Zorblat"] }
        let loaded = try #require(engines.suggestions.queue.sync { engines.suggestions.resolvedComputer() })

        await finishWork(of: engines)
        keyboard = nil
        await finishWork(of: engines)
        let next = makeKeyboard()
        await finishWork(of: engines)

        #expect(engines.suggestions.queue.sync { engines.suggestions.resolvedComputer() } === loaded)
        #expect(next.userVocabulary.contains("zorblat"))
    }

    @Test func enginesThatFailedAreLetGo() async {
        let engines = KeyboardPredictionEngines(language: language)
        // No such language, so which names are its everyday words cannot be read.
        _ = engines.updateVocabulary { $0.typingLanguages = ["xx"] }

        _ = spare.take()
        spare.keep(engines)
        await finishWork(of: engines)

        #expect(spare.take() == nil)
    }

    @Test func enginesAreKeptOnlyWhileNoKeyboardIsOnScreen() async {
        let engines = await keepNewEngines()
        var keyboard: KeyboardPredictionCoordinator? = makeKeyboard()
        let other = makeKeyboard()

        #expect(keyboard != nil)
        keyboard = nil
        await finishWork(of: engines)

        withExtendedLifetime(other) {
            #expect(spare.take() == nil)
        }
    }

    @Test func keyboardsOnScreenAtOnceShareNothing() async throws {
        _ = await keepNewEngines()
        let path = try KeyboardSwipeTestPath.through("the")
        let first = makeKeyboard()
        first.updateGeometry(KeyboardSwipeTestPath.letterKeys, keyboardSize: KeyboardSwipeTestPath.keyboardSize)
        first.reset()
        var firstText: String?
        first.decodeSwipe(path, wordCase: .asSpelled) { firstText = $0.insertText }

        // The other keyboard is typed on before the first one's word has arrived.
        let second = makeKeyboard()
        second.updateGeometry(mirroredKeys, keyboardSize: KeyboardSwipeTestPath.keyboardSize)
        second.updateVocabulary { $0.dictionaryPhrases = ["Zorblat"] }
        let secondText = swipedText(path, on: second)
        first.finishPendingSwipe()

        #expect(firstText?.contains("the") == true)
        #expect(secondText != firstText)
        #expect(first.userVocabulary.contains("zorblat") == false)
    }

    @Test func theNextKeyboardSwipesOnItsOwnKeys() async throws {
        let engines = await keepNewEngines()
        let path = try KeyboardSwipeTestPath.through("the")
        var keyboard: KeyboardPredictionCoordinator? = makeKeyboard()
        keyboard?.updateGeometry(mirroredKeys, keyboardSize: KeyboardSwipeTestPath.keyboardSize)
        _ = keyboard.map { swipedText(path, on: $0) }

        await finishWork(of: engines)
        keyboard = nil
        await finishWork(of: engines)
        let next = makeKeyboard()
        next.updateGeometry(KeyboardSwipeTestPath.letterKeys, keyboardSize: KeyboardSwipeTestPath.keyboardSize)

        #expect(swipedText(path, on: next)?.contains("the") == true)
    }

    /// A keyboard that opens on the number page reports no letter keys until the letters show.
    @Test func aKeyboardStartsOnItsLanguagesDefaultKeys() throws {
        let engine = KeyboardPredictionEngines(language: language).suggestions
        let defaultKeys = language.letterLayout.defaultGeometry.map {
            KeyboardCharacterKeyGeometry(character: Character($0.character.lowercased()), frame: $0.frame)
        }
        let path = try KeyboardSwipeTestPath.through("the", on: defaultKeys)
        let words = {
            try engine.queue.sync {
                try #require(engine.resolvedComputer()).swipeWords(for: path, previousWords: [], wordCase: .asSpelled, limit: 1)
            }
        }
        #expect(try words() == ["the"])

        let reported = KeyboardSwipeTestPath.letterKeys.map { PredictionKeyGeometry(character: $0.character, frame: $0.frame) }
        engine.queue.sync {
            engine.updateKeyboardGeometry(reported, spaceBars: [], keyboardSize: KeyboardSwipeTestPath.keyboardSize)
        }
        #expect(try words() != ["the"])

        engine.queue.sync { engine.start(language: language) }
        #expect(try words() == ["the"])
    }

    @Test func theNextKeyboardSuggestsOnlyWhatItsOwnMemoryLearned() async throws {
        let engines = await keepNewEngines()
        let learned = "zorblat"
        let use = #"{"firstForm":"\#(learned)","lowercaseUses":9,"capitalUses":0,"previousWords":{"am":9},"lastUsed":0}"#
        let saved = Data(#"{"rejections":[],"wordUses":[\#(use)],"capitals":[]}"#.utf8)
        let memory = TypingMemory(saved: try JSONDecoder().decode(TypingMemory.Saved.self, from: saved))
        let text = "I am " + learned.dropLast()
        var keyboard: KeyboardPredictionCoordinator? = makeKeyboard(memory: memory, text: text)
        let suggested = await suggestions(of: keyboard, engines: engines)
        #expect(suggested.contains(learned))

        await finishWork(of: engines)
        keyboard = nil
        await finishWork(of: engines)
        let next = await suggestions(of: makeKeyboard(text: text), engines: engines)

        #expect(next.isEmpty == false)
        #expect(next.contains(learned) == false)
    }

    @Test func onlyAnotherLanguageLetsGoOfTheLoadedEngine() throws {
        let engine = KeyboardPredictionEngines(language: language).suggestions
        let loaded = try #require(engine.queue.sync { engine.resolvedComputer() })
        let other = try #require(KeyboardTypingLanguage.catalog.languages.first { $0.identifier != language.identifier })

        engine.queue.sync { engine.setLanguage(language) }
        #expect(engine.queue.sync { engine.resolvedComputer() } === loaded)

        let otherLanguage = try TypingLanguage.bundled(identifier: other.identifier)
        engine.queue.sync { engine.setLanguage(otherLanguage) }
        #expect(engine.queue.sync { engine.resolvedComputer() } !== loaded)
    }

    /// Another keyboard's vocabulary changes, as when the system answers it late, then this one's own.
    @Test func aWordOfTheKeyboardsVocabularyIsNeverCorrected() async {
        let engines = await keepNewEngines()
        let word = "teh"
        let typedOn = makeKeyboard(text: word)
        let other = makeKeyboard()
        var bar = SuggestionBar.empty
        typedOn.onBarChange = { bar = $0 }
        typedOn.refresh(allowsAutocorrection: true)
        await finishWork(of: engines)
        #expect(bar.primary?.kind == .autocorrection)

        other.updateVocabulary { $0.dictionaryPhrases = [word] }
        typedOn.refresh(allowsAutocorrection: true)
        await finishWork(of: engines)
        #expect((bar.primary?.kind == .autocorrection) != typedOn.userVocabulary.contains(word))

        typedOn.updateVocabulary { $0.dictionaryPhrases = [word] }
        typedOn.refresh(allowsAutocorrection: true)
        await finishWork(of: engines)
        #expect(bar.primary?.kind != .autocorrection)
        #expect(typedOn.wordBoundaryEdit(separator: " ", allowsAutocorrection: true).deleteCount == 0)
    }

    /// The vocabulary changes while suggestions are still being worked out with the one before.
    @Test func aChangedVocabularyIsAskedForAgainWhileAnAnswerIsUnderWay() async {
        let engines = await keepNewEngines()
        let keyboard = makeKeyboard(text: "zorbla")
        var bar = SuggestionBar.empty
        keyboard.onBarChange = { bar = $0 }

        engines.suggestions.queue.suspend()
        keyboard.refresh(allowsAutocorrection: true)
        keyboard.updateVocabulary { $0.dictionaryPhrases = ["Zorblat"] }
        keyboard.refresh(allowsAutocorrection: true)
        engines.suggestions.queue.resume()
        await finishWork(of: engines)

        #expect(bar.items.contains { $0.text == "Zorblat" })
    }

    /// The vocabulary changes once an answer is worked out with the one before, but has yet to arrive.
    @Test func anAnswerThatArrivesAfterTheVocabularyChangedCorrectsNothing() async {
        let engines = await keepNewEngines()
        let word = "teh"
        let keyboard = makeKeyboard(text: word)

        keyboard.refresh(allowsAutocorrection: true)
        engines.suggestions.queue.sync {}
        keyboard.updateVocabulary { $0.dictionaryPhrases = [word] }
        await finishWork(of: engines)

        #expect(keyboard.wordBoundaryEdit(separator: " ", allowsAutocorrection: true).deleteCount == 0)
    }

    private var mirroredKeys: [KeyboardCharacterKeyGeometry] {
        KeyboardSwipeTestPath.letterKeys.map { key in
            KeyboardCharacterKeyGeometry(
                character: key.character,
                frame: key.frame.offsetBy(dx: KeyboardSwipeTestPath.keyboardSize.width - 2 * key.frame.midX, dy: 0)
            )
        }
    }

    private func makeKeyboard(memory: TypingMemory = TypingMemory(), text: String = "I am ") -> KeyboardPredictionCoordinator {
        KeyboardPredictionCoordinator(
            memory: memory,
            spareEngines: spare,
            textBeforeCursor: { text },
            selectedText: { nil },
            textAfterCursor: { nil },
            documentIdentifier: { nil }
        )
    }

    /// New engines, kept as those of a keyboard that went off screen.
    private func keepNewEngines() async -> KeyboardPredictionEngines {
        let engines = KeyboardPredictionEngines(language: language)
        _ = spare.take()
        spare.keep(engines)
        await finishWork(of: engines)
        return engines
    }

    /// Returns once everything asked of `engines` so far is done and its answers reached the main thread.
    private func finishWork(of engines: KeyboardPredictionEngines) async {
        engines.suggestions.queue.sync {}
        engines.tapCheck.queue.sync {}
        await withCheckedContinuation { done in
            DispatchQueue.main.async { done.resume() }
        }
    }

    private func suggestions(of keyboard: KeyboardPredictionCoordinator?, engines: KeyboardPredictionEngines) async -> [String] {
        var bar = SuggestionBar.empty
        keyboard?.onBarChange = { bar = $0 }
        keyboard?.refresh(allowsAutocorrection: true)
        await finishWork(of: engines)
        return bar.items.map { $0.text.lowercased() }
    }

    private func swipedText(_ path: [SwipeTouchSample], on keyboard: KeyboardPredictionCoordinator) -> String? {
        var text: String?
        keyboard.reset()
        keyboard.decodeSwipe(path, wordCase: .asSpelled) { text = $0.insertText }
        keyboard.finishPendingSwipe()
        return text
    }
}
