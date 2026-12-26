import Foundation
import KeyVoxLinguistics

/// Puts back what the speaker said where the rewrite has words nobody said or lost a whole phrase.
struct SpokenWordsRepair {
    private struct Suspect {
        let change: SpokenWordAlignment.Change
        let unsaid: [Int]
        let mayBeLost: Bool
    }

    /// How many words in a row have to be mostly repeats to be a loop, so an emphatic answer is not one.
    private static let loopLength = 12

    let wording: RewriteWording

    func repair(original: String, rewritten: String) -> String {
        let spokenWords = RepairTokenization.wordTokens(in: original)
        let written = RepairTokenization.wordTokens(in: rewritten)
        guard !spokenWords.isEmpty, !written.isEmpty else { return rewritten }

        let lost = LostPhrases(written: written)
        let invented = InventedWords(spoken: spokenWords, written: written, rewritten: rewritten)
        lazy var taggedWritten = RepairTokenization.taggedTokens(in: rewritten)
        // Finding the word roles is the slow part, so most rewrites are cleared by their words alone.
        let suspects = SpokenWordAlignment.changes(from: spokenWords, to: written).compactMap { change -> Suspect? in
            let change = withoutNumbersAtEnds(change, spoken: spokenWords, written: written)
            var unsaid = invented.unsaidWords(in: change)
            if wording == .mayReword, !unsaid.isEmpty {
                unsaid = invented.contentWords(among: unsaid, in: change, written: taggedWritten)
            }
            let mayBeLost = lost.mayHaveLostPhrase(in: change, spoken: spokenWords)
            guard !unsaid.isEmpty || mayBeLost, !hasLoop(spokenWords[change.spoken]) else { return nil }
            return Suspect(change: change, unsaid: unsaid, mayBeLost: mayBeLost)
        }
        guard !suspects.isEmpty else { return rewritten }

        let spoken = RepairTokenization.taggedTokens(in: original)
        let edits = suspects.compactMap { suspect -> SpokenTextRestoration.Edit? in
            let change = suspect.change
            if suspect.mayBeLost, lost.hasLostPhrase(in: change, spoken: spoken) { return .init(change: change, scope: .phrase) }
            guard !suspect.unsaid.isEmpty else { return nil }
            if wording == .mayReword,
               !invented.hasInvention(among: suspect.unsaid, in: change, spoken: spoken, written: taggedWritten) {
                return nil
            }
            return .init(change: change, scope: .words)
        }
        guard !edits.isEmpty else { return rewritten }
        return SpokenTextRestoration(original: original, spoken: spoken, rewritten: rewritten, written: written)
            .applying(edits)
    }

    /// A recognizer that gets stuck writes the same few words again and again, which nobody wants back.
    private func hasLoop(_ words: ArraySlice<RepairWordToken>) -> Bool {
        stride(from: words.startIndex, to: words.endIndex, by: Self.loopLength / 2).contains { start in
            let stretch = words[start...].prefix(Self.loopLength)
            guard start == words.startIndex || stretch.count == Self.loopLength else { return false }
            let pairs = zip(stretch, stretch.dropFirst()).map { [$0.normalized, $1.normalized] }
            return Set(pairs).count * 2 < pairs.count
        }
    }

    /// Leaves out a number at either end of a change that the rewrite wrote in digits, since the number repairs look
    /// after it, so the words next to it are judged on their own.
    private func withoutNumbersAtEnds(
        _ change: SpokenWordAlignment.Change,
        spoken: [RepairWordToken],
        written: [RepairWordToken]
    ) -> SpokenWordAlignment.Change {
        func isNumber(_ token: RepairWordToken) -> Bool {
            token.hasDigit || RepairNumberParsing.canStartSpellOutIntegerParsing(token.normalized)
        }
        var spokenRange = change.spoken
        var writtenRange = change.written
        let opening = (
            spoken: spoken[spokenRange].prefix(while: isNumber).count,
            written: written[writtenRange].prefix(while: \.hasDigit).count
        )
        if opening.spoken > 0, opening.written > 0 {
            spokenRange = spokenRange.dropFirst(opening.spoken)
            writtenRange = writtenRange.dropFirst(opening.written)
            // A short word right behind the digits is their unit or time of day.
            if let unit = written[writtenRange].first, unit.normalized.count <= 3 { return change }
        }
        let closing = (
            spoken: spoken[spokenRange].reversed().prefix(while: isNumber).count,
            written: written[writtenRange].reversed().prefix(while: \.hasDigit).count
        )
        if closing.spoken > 0, closing.written > 0 {
            spokenRange = spokenRange.dropLast(closing.spoken)
            writtenRange = writtenRange.dropLast(closing.written)
        }
        // A number left in the middle belongs to the same one, or to one the speaker corrected.
        guard !spoken[spokenRange].contains(where: isNumber) else { return change }
        return .init(spoken: spokenRange, written: writtenRange)
    }
}
