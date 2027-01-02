/// How close words must sound to an entry, by what they are.
struct SoundMatchRequirement {
    let evidence: SoundMatchPolicy.Evidence
    var penalty = 0.0

    /// Nil for a single word that was said as itself because it is known.
    init?(_ words: ArraySlice<SoundMatchWord>) {
        guard words.count > 1 else {
            switch words.first?.standing {
            case .unknown: evidence = .unknownWord
            case .listed: evidence = .listedWord
            case .everyday, .known, nil: return nil
            }
            return
        }
        let everydayWordCount = words.count { $0.standing == .everyday }
        guard everydayWordCount < words.count else {
            evidence = .everydayWords
            return
        }
        evidence = words.contains { $0.standing == .unknown } ? .wordsWithUnknown : .knownWords
        penalty = Double(everydayWordCount) * SoundMatchPolicy.everydayWordPenalty
    }

    func minimumSimilarity(phonemeCount: Int) -> Double? {
        SoundMatchPolicy.minimumSimilarity(for: evidence, phonemeCount: phonemeCount)
            .map { $0 + penalty - SoundMatchPolicy.tolerance }
    }

    func isMet(by similarity: Double, phonemeCount: Int) -> Bool {
        minimumSimilarity(phonemeCount: phonemeCount).map { similarity >= $0 } ?? false
    }
}
