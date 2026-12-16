import KeyVoxCore

enum BoundaryHead {
    static func edit(_ scores: [Float], word: Int, thresholds: TextTaggerConfiguration.Thresholds)
        -> DictationTextTagEdit? {
        guard scores[1] != scores[2] else { return nil }
        let remove = scores[1] > scores[2]
        let best = remove ? scores[1] : scores[2]
        guard best > scores[0], best > (remove ? thresholds.boundaryRemove : thresholds.boundaryComma)
        else { return nil }
        return .replaceBoundary(wordIndex: word, replacement: remove ? .space : .comma)
    }
}
