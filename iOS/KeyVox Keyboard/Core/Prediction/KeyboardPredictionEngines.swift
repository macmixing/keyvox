import Foundation
import KeyVoxPredictiveKeyboard

/// The keyboard's two prediction engines, one for suggestions and one for the taps close to a letter
/// key, and the user's vocabulary they were last handed. Every appearance of the keyboard has a
/// controller of its own, so the keyboard's process keeps one pair for all of them (`shared`), and the
/// vocabulary is built and handed over only when what it is made from changes. Keyboards in two apps
/// can be open in one process; the engines follow the coordinator that types (`take(for:)`). Use from
/// the main thread.
final class KeyboardPredictionEngines {
    static let shared = KeyboardPredictionEngines(language: KeyboardTypingLanguage.current)

    let suggestions: KeyboardPredictionEngine
    let tapCheck: KeyboardPredictionEngine
    /// The user's KeyVox Dictionary, contact names, and text replacements, without what the
    /// keyboard learned from their typing.
    private(set) var vocabulary = PersonalVocabulary.empty
    /// Counts the vocabularies handed to the engines.
    private(set) var vocabularyNumber = 0

    private var vocabularySources = KeyboardVocabularySources()
    private weak var user: KeyboardPredictionCoordinator?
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

    /// Whether `coordinator` is the one the engines work for.
    func isUsed(by coordinator: KeyboardPredictionCoordinator) -> Bool {
        user === coordinator
    }

    /// Has the engines work for `coordinator` from now on. Returns whether they worked for another
    /// before, whose language, key frames, and learned words they then still have.
    func take(for coordinator: KeyboardPredictionCoordinator) -> Bool {
        guard user !== coordinator else { return false }
        user = coordinator
        return true
    }

    /// Changes what the user's vocabulary is made from and, when that makes another vocabulary, hands
    /// it to both engines, with which of its known names are everyday words of any of the languages
    /// the user selected, worked out on the suggestion engine's queue and handed to the tap-check
    /// engine from there.
    func updateVocabulary(_ change: (inout KeyboardVocabularySources) -> Void) {
        let previousSources = vocabularySources
        change(&vocabularySources)
        guard vocabularySources != previousSources else { return }
        vocabularyNumber += 1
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
    }
}
