import KeyVoxCore

enum BoundaryHead {
    /// Removes a sentence break when the chance that it should stay is low enough. The caller only
    /// asks at chunk joins, so breaks inside a chunk are never edited.
    static func edit(_ scores: [Float], word: Int, cutoff: Float) -> DictationTextTagEdit? {
        scores[1] + scores[2] > cutoff ? .replaceBoundary(wordIndex: word, replacement: .space) : nil
    }
}
