import Foundation
import KeyVoxPredictiveKeyboard

/// A keyboard's two prediction engines, one for suggestions and one for the taps close to a letter
/// key, and the user's vocabulary they were last handed, which is built and handed over only when what
/// it is made from changes. One keyboard types with them at a time (`KeyboardSpareEngines`). Use from
/// the main thread.
final class KeyboardPredictionEngines {
    let suggestions: KeyboardPredictionEngine
    let tapCheck: KeyboardPredictionEngine
    /// The user's KeyVox Dictionary, contact names, and text replacements, without what the
    /// keyboard learned from their typing.
    private(set) var vocabulary = PersonalVocabulary.empty

    private var vocabularySources = KeyboardVocabularySources()
    // Owned by `suggestions.queue`.
    private let everydayKnownNames = KeyboardEverydayKnownNames()

    init(language: TypingLanguage) {
        suggestions = KeyboardPredictionEngine(language: language, label: "org.keyvox.keyboard.prediction", qos: .userInitiated)
        tapCheck = KeyboardPredictionEngine(
            language: language,
            label: "org.keyvox.keyboard.prediction.tap-check",
            qos: .userInteractive
        )
    }

    /// Starts typing for a keyboard in `language` with what it learned in it, whatever the keyboard
    /// before typed in and on which keys.
    func start(language: TypingLanguage, learnedWords: LearnedVocabulary) {
        suggestions.queue.async { [suggestions] in
            suggestions.start(language: language)
            suggestions.updateLearnedWords(learnedWords)
        }
        tapCheck.queue.async { [tapCheck] in
            tapCheck.start(language: language)
        }
    }

    /// Changes what the user's vocabulary is made from and, when that makes another vocabulary, hands
    /// it to both engines, with which of its known names are everyday words of any of the languages
    /// the user selected, worked out on the suggestion engine's queue and handed to the tap-check
    /// engine from there. Returns whether it made another.
    func updateVocabulary(_ change: (inout KeyboardVocabularySources) -> Void) -> Bool {
        let previousSources = vocabularySources
        change(&vocabularySources)
        guard vocabularySources != previousSources else { return false }
        let vocabulary = KeyboardPersonalVocabularyBuilder.vocabulary(from: vocabularySources)
        self.vocabulary = vocabulary
        suggestions.queue.async { [suggestions, tapCheck, everydayKnownNames, typingLanguages = vocabularySources.typingLanguages] in
            let everydayKnownNames = everydayKnownNames.resolved(
                knownNames: vocabulary.knownNames,
                typingLanguages: typingLanguages
            )
            suggestions.updateVocabulary(vocabulary, everydayKnownNames: everydayKnownNames)
            tapCheck.queue.async {
                tapCheck.updateVocabulary(vocabulary, everydayKnownNames: everydayKnownNames)
            }
        }
        return true
    }

    /// Calls `body` on the main thread once everything asked of the engines is done, with whether any
    /// of it failed. Call from any thread.
    func whenDone(_ body: @escaping (_ failed: Bool) -> Void) {
        suggestions.queue.async { [suggestions, tapCheck, everydayKnownNames] in
            let failed = suggestions.hasFailed || everydayKnownNames.hasFailed
            tapCheck.queue.async {
                let failed = failed || tapCheck.hasFailed
                DispatchQueue.main.async { body(failed) }
            }
        }
    }
}
