import Foundation

public struct ReplacementScore {
    public let text: Double
    public let phonetic: Double
    public let context: Double
    public let final: Double
}

public struct ReplacementScorer {
    public static let balanced = ReplacementScorer(
        textWeight: 0.50,
        phoneticWeight: 0.40,
        contextWeight: 0.10,
        ambiguityMargin: 0.05,
        commonWordOverrideThreshold: 0.94,
        minimumPhoneticSimilarity: 0.65
    )

    public let textWeight: Double
    public let phoneticWeight: Double
    public let contextWeight: Double
    public let ambiguityMargin: Double
    public let commonWordOverrideThreshold: Double
    public let minimumPhoneticSimilarity: Double

    public init(
        textWeight: Double,
        phoneticWeight: Double,
        contextWeight: Double,
        ambiguityMargin: Double,
        commonWordOverrideThreshold: Double,
        minimumPhoneticSimilarity: Double = 0.65
    ) {
        self.textWeight = textWeight
        self.phoneticWeight = phoneticWeight
        self.contextWeight = contextWeight
        self.ambiguityMargin = ambiguityMargin
        self.commonWordOverrideThreshold = commonWordOverrideThreshold
        self.minimumPhoneticSimilarity = minimumPhoneticSimilarity
    }

    public func threshold(for tokenCount: Int) -> Double {
        switch tokenCount {
        case 1:
            return 0.90
        case 2:
            return 0.80
        default:
            return 0.78
        }
    }

    public func score(
        observedText: String,
        observedPhonetic: String,
        candidateText: String,
        candidatePhonetic: String,
        previousToken: String?,
        nextToken: String?
    ) -> ReplacementScore {
        let textScore = similarity(lhs: observedText, rhs: candidateText)
        let phoneticScore = similarity(lhs: observedPhonetic, rhs: candidatePhonetic)
        let contextScore = contextScore(previousToken: previousToken, nextToken: nextToken)

        let finalScore = (textWeight * textScore)
            + (phoneticWeight * phoneticScore)
            + (contextWeight * contextScore)

        return ReplacementScore(
            text: textScore,
            phonetic: phoneticScore,
            context: contextScore,
            final: finalScore
        )
    }

    public func hasRequiredPhoneticSimilarity(
        observedText: String,
        candidateText: String,
        phoneticSimilarity: Double
    ) -> Bool {
        observedText == candidateText || phoneticSimilarity >= minimumPhoneticSimilarity
    }

    private func contextScore(previousToken: String?, nextToken: String?) -> Double {
        var score = 0.45

        if let previousToken, !previousToken.isEmpty {
            score += 0.25
        }

        if let nextToken, !nextToken.isEmpty {
            score += 0.25
        }

        return min(score, 1.0)
    }

    public func similarity(lhs: String, rhs: String) -> Double {
        guard !lhs.isEmpty && !rhs.isEmpty else { return 0 }
        if lhs == rhs { return 1 }

        if let measured = ShortASCIIEditDistance.measure(lhs, rhs) {
            return similarity(distance: measured.distance, maxLength: measured.longerLength)
        }

        return similarity(distance: levenshtein(lhs, rhs), maxLength: max(lhs.count, rhs.count))
    }

    private func similarity(distance: Int, maxLength: Int) -> Double {
        guard maxLength > 0 else { return 0 }

        return max(0, 1 - (Double(distance) / Double(maxLength)))
    }

    // Spelling similarity that counts two swapped neighboring letters as a single edit.
    func transpositionAwareSimilarity(lhs: String, rhs: String) -> Double {
        guard !lhs.isEmpty && !rhs.isEmpty else { return 0 }
        if lhs == rhs { return 1 }

        let lhsChars = Array(lhs)
        let rhsChars = Array(rhs)
        var distances = Array(
            repeating: Array(repeating: 0, count: rhsChars.count + 1),
            count: lhsChars.count + 1
        )
        for i in 0...lhsChars.count { distances[i][0] = i }
        for j in 0...rhsChars.count { distances[0][j] = j }

        for i in 1...lhsChars.count {
            for j in 1...rhsChars.count {
                let substitutionCost = lhsChars[i - 1] == rhsChars[j - 1] ? 0 : 1
                distances[i][j] = min(
                    distances[i - 1][j] + 1,
                    distances[i][j - 1] + 1,
                    distances[i - 1][j - 1] + substitutionCost
                )
                if i > 1, j > 1,
                   lhsChars[i - 1] == rhsChars[j - 2],
                   lhsChars[i - 2] == rhsChars[j - 1] {
                    distances[i][j] = min(distances[i][j], distances[i - 2][j - 2] + 1)
                }
            }
        }

        let maxLength = max(lhsChars.count, rhsChars.count)
        return max(0, 1 - (Double(distances[lhsChars.count][rhsChars.count]) / Double(maxLength)))
    }

    private func levenshtein(_ lhs: String, _ rhs: String) -> Int {
        let lhsChars = Array(lhs)
        let rhsChars = Array(rhs)

        if lhsChars.isEmpty { return rhsChars.count }
        if rhsChars.isEmpty { return lhsChars.count }

        var previous = Array(0...rhsChars.count)
        var current = Array(repeating: 0, count: rhsChars.count + 1)

        for (i, lhsChar) in lhsChars.enumerated() {
            current[0] = i + 1
            for (j, rhsChar) in rhsChars.enumerated() {
                let substitutionCost = lhsChar == rhsChar ? 0 : 1
                current[j + 1] = min(
                    current[j] + 1,
                    previous[j + 1] + 1,
                    previous[j] + substitutionCost
                )
            }
            swap(&previous, &current)
        }

        return previous[rhsChars.count]
    }
}
