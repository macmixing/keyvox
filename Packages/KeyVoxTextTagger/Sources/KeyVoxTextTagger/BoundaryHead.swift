import KeyVoxCore

/// Decides from the words around a sentence period whether the period is wrong.
enum BoundaryHead {
    /// Class zero keeps the period. Class one joins the two sentences and lowers the capital that opened the
    /// second, class two joins them and keeps that capital.
    static func edits(_ probabilities: [Float], word: Int, capitalized: Bool, threshold: Float) -> [DictationTextTagEdit] {
        guard 1 - probabilities[0] > threshold else { return [] }
        let join = DictationTextTagEdit.replaceBoundary(wordIndex: word, replacement: .space)
        guard capitalized, probabilities[1] > probabilities[2] else { return [join] }
        return [join, .setCasing(wordIndex: word, casing: .lowercase)]
    }
}
