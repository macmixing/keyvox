/// Two pronunciations side by side, sound by sound, the way that leaves the least between them.
public struct SoundDifference {
    public struct Step {
        /// The sound on each side, or nil where a side has none.
        public let first: Phoneme?
        public let second: Phoneme?
        /// From 0 for the same sound up to 1 for a sound of its own, or a little more.
        public let cost: Double

        /// Whether a consonant became another one or got lost. Glides, "h", and an "r" that only colors the vowel
        /// before it come and go.
        public let changesConsonant: Bool
    }

    public let steps: [Step]

    public init(between first: [Phoneme], and second: [Phoneme]) {
        let width = second.count + 1
        var costs = [Int32](repeating: 0, count: (first.count + 1) * width)
        for column in second.indices { costs[column + 1] = costs[column] + Self.gap(second[column]) }
        for row in first.indices {
            let above = row * width
            let here = above + width
            costs[here] = costs[above] + Self.gap(first[row])
            for column in second.indices {
                costs[here + column + 1] = min(
                    costs[above + column] + Self.substitution(first[row], second[column]),
                    costs[above + column + 1] + Self.gap(first[row]),
                    costs[here + column] + Self.gap(second[column])
                )
            }
        }

        var steps: [Step] = []
        var row = first.count
        var column = second.count
        func step(isInFirst: Bool, isInSecond: Bool, cost: Int32) {
            if isInFirst { row -= 1 }
            if isInSecond { column -= 1 }
            let heard = isInFirst ? first[row] : nil
            let other = isInSecond ? second[column] : nil
            let changesConsonant = if let heard, let other, !heard.isVowel, !other.isVowel {
                heard != other
            } else {
                isInFirst && other != .er && Self.isFirm(first, at: row)
                    || isInSecond && heard != .er && Self.isFirm(second, at: column)
            }
            steps.append(Step(
                first: heard,
                second: other,
                cost: Double(cost) / Double(PhonemeCosts.whole),
                changesConsonant: changesConsonant
            ))
        }
        while row > 0 || column > 0 {
            let cost = costs[row * width + column]
            if row > 0, column > 0 {
                let substitution = Self.substitution(first[row - 1], second[column - 1])
                if cost == costs[(row - 1) * width + column - 1] + substitution {
                    step(isInFirst: true, isInSecond: true, cost: substitution)
                    continue
                }
            }
            if row > 0, cost == costs[(row - 1) * width + column] + Self.gap(first[row - 1]) {
                step(isInFirst: true, isInSecond: false, cost: Self.gap(first[row - 1]))
            } else {
                step(isInFirst: false, isInSecond: true, cost: Self.gap(second[column - 1]))
            }
        }
        self.steps = steps.reversed()
    }

    /// Whether a phoneme is a consonant that is always heard where it stands.
    private static func isFirm(_ phonemes: [Phoneme], at index: Int) -> Bool {
        switch phonemes[index] {
        case .w, .y, .hh: false
        case .r: index == 0 || index + 1 < phonemes.count && phonemes[index + 1].isVowel
        default: !phonemes[index].isVowel
        }
    }

    private static func substitution(_ first: Phoneme, _ second: Phoneme) -> Int32 {
        PhonemeCosts.substitutions[Int(first.rawValue) * PhonemeCosts.count + Int(second.rawValue)]
    }

    private static func gap(_ phoneme: Phoneme) -> Int32 { PhonemeCosts.gaps[Int(phoneme.rawValue)] }
}
