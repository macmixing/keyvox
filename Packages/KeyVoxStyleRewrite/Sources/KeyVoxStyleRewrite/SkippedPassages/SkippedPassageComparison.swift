import Foundation

/// Finds the stretches of a dictation that its rewrite left out.
struct SkippedPassageComparison: Sendable {
    struct Passage: Equatable, Sendable {
        /// The dictated words that are missing.
        let dictated: Range<Int>
        /// The rewritten words standing in their place, usually none.
        let rewritten: Range<Int>
    }

    let dictated: String
    let rewritten: String
    let dictatedWords: [RepairWordToken]
    let rewrittenWords: [RepairWordToken]
    let passages: [Passage]

    private static let minimumMissingWords = 12
    private static let minimumUnrepeatedWords = 8
    private static let minimumUnrepeatedShare = 0.5
    /// Words of the surrounding text that still count as near by.
    private static let nearbyReach = 4

    /// Words a rewrite drops on purpose, or that say too little to show that something was lost.
    private static let fillerWords: Set<String> = [
        "um", "uh", "uhm", "hmm", "er", "like", "you", "know", "i", "mean", "so", "well", "yeah", "okay", "oh",
        "and", "just", "kind", "of", "sort", "a", "the", "to", "no", "wait", "sorry", "actually", "it", "its",
        "is", "that",
    ]

    /// Runs off the main actor because long dictations are compared here.
    static func make(dictated: String, rewritten: String) async -> SkippedPassageComparison {
        SkippedPassageComparison(dictated: dictated, rewritten: rewritten)
    }

    init(dictated: String, rewritten: String) {
        self.dictated = dictated
        self.rewritten = rewritten
        dictatedWords = RepairTokenization.wordTokens(in: dictated)
        rewrittenWords = RepairTokenization.wordTokens(in: rewritten)

        let source = dictatedWords.map(\.normalized)
        let result = rewrittenWords.map(\.normalized)
        let changes = WordRunAlignment(source: source, result: result).changes()
        let boundaries = DictatedPassageBoundaries(text: dictated, words: dictatedWords)

        var passages: [Passage] = []
        for (index, change) in changes.enumerated()
            where Self.isSkipped(change, source: source, result: result) {
            let start = max(
                index > 0 ? changes[index - 1].source.upperBound : 0,
                passages.last?.dictated.upperBound ?? 0
            )
            let end = index + 1 < changes.count ? changes[index + 1].source.lowerBound : source.count
            var passage = boundaries.settled(
                Passage(dictated: change.source, rewritten: change.result),
                within: start..<end
            )
            if let previous = passages.last, previous.dictated.upperBound == passage.dictated.lowerBound {
                passages.removeLast()
                passage = Passage(
                    dictated: previous.dictated.lowerBound..<passage.dictated.upperBound,
                    rewritten: previous.rewritten.lowerBound..<passage.rewritten.upperBound
                )
            }
            passages.append(passage)
        }
        self.passages = passages
    }

    private static func isSkipped(
        _ change: WordRunAlignment.Change,
        source: [String],
        result: [String]
    ) -> Bool {
        let missing = change.source
        guard missing.count - change.result.count >= minimumMissingWords else { return false }

        // Stutters and self-corrections are said again close to where they were removed.
        let nearby = Set(
            source[max(0, missing.lowerBound - missing.count)..<missing.lowerBound]
                + source[missing.upperBound..<min(source.count, missing.upperBound + missing.count + nearbyReach)]
                + result[
                    max(0, change.result.lowerBound - nearbyReach)
                        ..< min(result.count, change.result.upperBound + nearbyReach)
                ]
        )
        let meaningful = source[missing].filter { !fillerWords.contains($0) }
        let unrepeated = meaningful.filter { !nearby.contains($0) }
        return unrepeated.count >= minimumUnrepeatedWords
            && Double(unrepeated.count) >= minimumUnrepeatedShare * Double(meaningful.count)
    }
}
