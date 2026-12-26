import Foundation
import KeyVoxLinguistics

/// Finds whole phrases a rewrite left out with nothing nearby that accounts for them.
struct LostPhrases {
    let written: [RepairWordToken]

    /// Fewer missing content words than this is ordinary tidying.
    private static let contentWordMinimum = 3
    /// A phrase with this many missing words of any kind needs fewer content words to matter.
    private static let phraseLength = 5
    private static let contentWordMinimumInPhrase = 2
    /// How far from the gap the rewrite may say the same thing.
    private static let reach = 8
    /// How many words somebody has to repeat to be starting over.
    private static let restartLength = 2

    /// Whether enough words are missing for a phrase, before asking what kind of words they are.
    func mayHaveLostPhrase(in change: SpokenWordAlignment.Change, spoken: [RepairWordToken]) -> Bool {
        guard change.spoken.count >= Self.contentWordMinimum,
              change.spoken.count > change.written.count,
              !written[change.written].contains(where: \.hasDigit) else {
            return false
        }
        let missing = Set(spoken[change.spoken].map(\.normalized)).subtracting(keptWords(near: change))
        return missing.count >= Self.contentWordMinimum
    }

    func hasLostPhrase(in change: SpokenWordAlignment.Change, spoken: [RepairTaggedToken]) -> Bool {
        let kept = keptWords(near: change)
        let missing = spoken[change.spoken].filter { $0.tag != .interjection && !kept.contains($0.token.normalized) }
        let contentWords = Set(missing.lazy.filter(\.isContentWord).map(\.root)).count

        // The first attempt of somebody who starts over was meant to go, unless it said a lot more.
        if isRestart(change, spoken: spoken) { return contentWords > Self.contentWordMinimum }
        if contentWords >= Self.contentWordMinimumInPhrase,
           Set(missing.map(\.token.normalized)).count >= Self.phraseLength {
            return true
        }
        // A few verbs alone are often a phrase that only buys time.
        return contentWords >= Self.contentWordMinimum && missing.contains { $0.isContentWord && $0.tag != .verb }
    }

    private func keptWords(near change: SpokenWordAlignment.Change) -> Set<String> {
        let nearby = change.written.lowerBound - Self.reach..<change.written.upperBound + Self.reach
        return Set(written[nearby.clamped(to: written.indices)].map(\.normalized))
    }

    /// Whether the phrase opens with the words that follow it, or closes with the words that come before it.
    private func isRestart(_ change: SpokenWordAlignment.Change, spoken: [RepairTaggedToken]) -> Bool {
        func words(from start: Int) -> [String] {
            spoken[(start..<start + Self.restartLength).clamped(to: spoken.indices)].map(\.token.normalized)
        }
        let start = change.spoken.lowerBound
        let end = change.spoken.upperBound
        return words(from: start) == words(from: end)
            || words(from: start - Self.restartLength) == words(from: end - Self.restartLength)
    }
}
