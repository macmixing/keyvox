import KeyVoxCore

/// Decides from a word in its sentence whether its capital is wrong.
enum CasingHead {
    /// Class zero keeps the capital.
    static func edit(_ probabilities: [Float], word: Int, threshold: Float) -> DictationTextTagEdit? {
        1 - probabilities[0] > threshold ? .setCasing(wordIndex: word, casing: .lowercase) : nil
    }
}
