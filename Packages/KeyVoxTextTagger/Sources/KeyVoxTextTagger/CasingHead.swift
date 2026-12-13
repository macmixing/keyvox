import KeyVoxCore

enum CasingHead {
    static func edit(_ scores: [Float], word: Int, threshold: Float) -> DictationTextTagEdit? {
        let actions: [DictationWordCasing] = [.lowercase, .capitalized, .allCaps]
        guard let index = scores.uniqueWinner(above: threshold) else { return nil }
        return .setCasing(wordIndex: word, casing: actions[index-1])
    }
}
