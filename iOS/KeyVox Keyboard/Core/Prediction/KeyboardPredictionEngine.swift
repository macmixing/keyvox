import CoreGraphics
import Foundation
import KeyVoxPredictiveKeyboard

/// A prediction engine with a serial queue of its own for one typing language. It is created the
/// first time work on `queue` needs it and is kept up to date with the letter keys' layout, the
/// user's vocabulary with which of its known names are everyday words of the user's typing
/// languages, and what the keyboard learned from the user's typing in the language from the
/// start. Changing the language lets go of the engine, so only one language's files stay loaded,
/// and the next one is created for the new language with the same vocabulary and the learned words
/// handed over last, which the host replaces with the new language's. Learned words it already has
/// cost nothing. Everything other than `queue` is owned by `queue`.
final class KeyboardPredictionEngine {
    let queue: DispatchQueue
    private var language: TypingLanguage
    private var computer: PredictionComputer?
    private var pendingGeometry: (keys: [PredictionKeyGeometry], spaceBars: [CGRect], size: CGSize)?
    private var vocabulary: (words: PersonalVocabulary, everydayKnownNames: EverydayKnownNames)?
    private var learnedWords: LearnedVocabulary?
    /// Whether the engine could not be created, or could not take in what it was handed.
    private(set) var hasFailed = false

    init(language: TypingLanguage, label: String, qos: DispatchQoS) {
        self.language = language
        queue = DispatchQueue(label: label, qos: qos)
    }

    /// Starts typing for a keyboard in `language` that has yet to report its letter keys: the
    /// language's default layout stands in for the frames the keyboard before reported. Call on `queue`.
    func start(language: TypingLanguage) {
        setLanguage(language)
        pendingGeometry = nil
        computer?.resetKeyboardGeometry()
    }

    /// Types in `language` from now on: the engine for the previous one is let go, and the letter
    /// keys' frames are waited for again, the new language's default layout standing in until they
    /// come. Call on `queue`.
    func setLanguage(_ language: TypingLanguage) {
        guard KeyboardTypingLanguage.isSame(language, self.language) == false else { return }
        self.language = language
        computer = nil
        pendingGeometry = nil
        hasFailed = false
    }

    /// The engine, created the first time it is needed. Call on `queue`.
    func resolvedComputer() -> PredictionComputer? {
        if let computer { return computer }
        guard hasFailed == false else { return nil }
        guard let engine = try? PredictiveEngine(language: language) else {
            hasFailed = true
            return nil
        }
        let computer = PredictionComputer(engine: engine)
        if let pendingGeometry {
            computer.updateKeyboardGeometry(
                pendingGeometry.keys,
                spaceBars: pendingGeometry.spaceBars,
                keyboardSize: pendingGeometry.size
            )
            self.pendingGeometry = nil
        }
        if let vocabulary {
            takeIn { try computer.updateVocabulary(vocabulary.words, everydayKnownNames: vocabulary.everydayKnownNames) }
        }
        if let learnedWords {
            takeIn { try computer.updateLearnedWords(learnedWords) }
        }
        self.computer = computer
        return computer
    }

    /// Call on `queue`.
    func updateKeyboardGeometry(_ keys: [PredictionKeyGeometry], spaceBars: [CGRect], keyboardSize: CGSize) {
        if let computer {
            computer.updateKeyboardGeometry(keys, spaceBars: spaceBars, keyboardSize: keyboardSize)
        } else {
            pendingGeometry = (keys, spaceBars, keyboardSize)
        }
    }

    /// Call on `queue`.
    func updateVocabulary(_ vocabulary: PersonalVocabulary, everydayKnownNames: EverydayKnownNames) {
        self.vocabulary = (vocabulary, everydayKnownNames)
        takeIn { try computer?.updateVocabulary(vocabulary, everydayKnownNames: everydayKnownNames) }
    }

    /// Call on `queue`.
    func updateLearnedWords(_ learned: LearnedVocabulary) {
        guard learned != learnedWords else { return }
        learnedWords = learned
        takeIn { try computer?.updateLearnedWords(learned) }
    }

    private func takeIn(_ update: () throws -> Void) {
        do {
            try update()
        } catch {
            hasFailed = true
        }
    }
}
