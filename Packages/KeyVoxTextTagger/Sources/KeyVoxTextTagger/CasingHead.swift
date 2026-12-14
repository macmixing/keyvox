import KeyVoxCore

enum CasingHead {
    /// Lowercases a capital the model scores above the cutoff. The tagger never adds capitals.
    static func edit(_ scores: [Float], word: Int, cutoff: Float) -> DictationTextTagEdit? {
        scores[1] > cutoff ? .setCasing(wordIndex: word, casing: .lowercase) : nil
    }
}
