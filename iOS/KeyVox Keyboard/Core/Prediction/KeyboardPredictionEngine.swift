import CoreGraphics
import Foundation
import KeyVoxPredictiveKeyboard

/// A prediction engine with a serial queue of its own for one typing language. It is created the
/// first time work on `queue` needs it and is kept up to date with the letter keys' layout, the
/// user's vocabulary with which of its known names are everyday words of the user's typing
/// languages, and what the keyboard learned from the user's typing in the language from the
/// start. Changing the language lets go of the engine, so only one language's files stay loaded,
/// and the next one is created for the new language with the same vocabulary and the learned words
/// handed over last, which the host replaces with the new language's. What it was handed is kept, so
/// the same learned words again cost nothing and an engine that failed to take something in can be
/// created over (`prepare()`). Everything other than `queue` is owned by `queue`.
final class KeyboardPredictionEngine {
    let queue: DispatchQueue
    private var language: TypingLanguage
    private var computer: PredictionComputer?
    private var geometry: (keys: [PredictionKeyGeometry], spaceBars: [CGRect], size: CGSize)?
    private var vocabulary: (words: PersonalVocabulary, everydayKnownNames: EverydayKnownNames)?
    private var learnedWords: LearnedVocabulary?
    /// Whether the engine could not be created, or could not take in what it was handed.
    private var isIncomplete = false

    init(language: TypingLanguage, label: String, qos: DispatchQoS) {
        self.language = language
        queue = DispatchQueue(label: label, qos: qos)
    }

    /// Types in `language` from now on: the engine for another language or layout is let go, and the
    /// letter keys' frames are waited for again, the new language's default layout standing in until
    /// they come. Call on `queue`.
    func setLanguage(_ language: TypingLanguage) {
        guard KeyboardTypingLanguage.isSame(language, self.language) == false else { return }
        self.language = language
        computer = nil
        geometry = nil
        isIncomplete = false
    }

    /// Creates the engine ahead of the first word that needs it, trying again where it could not be
    /// created, or could not take in what it was handed, before. Call on `queue`.
    func prepare() {
        if isIncomplete {
            isIncomplete = false
            computer = nil
        }
        _ = resolvedComputer()
    }

    /// The engine, created the first time it is needed. Call on `queue`.
    func resolvedComputer() -> PredictionComputer? {
        if let computer { return computer }
        guard isIncomplete == false else { return nil }
        guard let engine = try? PredictiveEngine(language: language) else {
            isIncomplete = true
            return nil
        }
        let computer = PredictionComputer(engine: engine)
        self.computer = computer
        applyGeometry()
        applyVocabulary()
        applyLearnedWords()
        return computer
    }

    /// Call on `queue`.
    func updateKeyboardGeometry(_ keys: [PredictionKeyGeometry], spaceBars: [CGRect], keyboardSize: CGSize) {
        geometry = (keys, spaceBars, keyboardSize)
        applyGeometry()
    }

    /// Call on `queue`.
    func updateVocabulary(_ vocabulary: PersonalVocabulary, everydayKnownNames: EverydayKnownNames) {
        self.vocabulary = (vocabulary, everydayKnownNames)
        applyVocabulary()
    }

    /// Call on `queue`.
    func updateLearnedWords(_ learned: LearnedVocabulary) {
        guard learned != learnedWords else { return }
        learnedWords = learned
        applyLearnedWords()
    }

    private func applyGeometry() {
        guard let geometry else { return }
        computer?.updateKeyboardGeometry(geometry.keys, spaceBars: geometry.spaceBars, keyboardSize: geometry.size)
    }

    private func applyVocabulary() {
        guard let computer, let vocabulary else { return }
        do {
            try computer.updateVocabulary(vocabulary.words, everydayKnownNames: vocabulary.everydayKnownNames)
        } catch {
            isIncomplete = true
        }
    }

    private func applyLearnedWords() {
        guard let computer, let learnedWords else { return }
        do {
            try computer.updateLearnedWords(learnedWords)
        } catch {
            isIncomplete = true
        }
    }
}
