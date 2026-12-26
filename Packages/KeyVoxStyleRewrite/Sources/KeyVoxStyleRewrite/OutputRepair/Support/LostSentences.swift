import Foundation
import KeyVoxLinguistics

/// Finds whole dictated sentences a rewrite left out by mistake. Speakers take back parts of what they say all the
/// time, and those are meant to go, so anything that could be a correction, a repeat, or a rewording is left out.
struct LostSentences {
    let original: String
    let rewritten: String
    let spoken: [RepairWordToken]
    let written: [RepairWordToken]
    let changes: [SpokenWordAlignment.Change]
    let wording: RewriteWording

    /// Fewer missing words than this could be an aside or a sentence somebody gave up on.
    private static let missingWordMinimum = 7
    /// Hardly anybody takes back this many different words at once, so they count wherever the sentences around them
    /// end, unless they are all one sentence, which may be a single long correction.
    private static let longPassage = 20
    /// The rewrite may have one word in place of this many, or it says the passage another way.
    private static let longPassageShare = 8
    private static let contentWordMinimum = 2
    /// How far around the gap the rewrite may say the same thing.
    private static let reach = 8
    /// Up to this many words, the last thing said may be what takes the rest back.
    private static let remarkLength = 5
    /// A sentence or two at either end of a text may be an instruction for the rewrite instead of part of the text.
    private static let instructionLength = 2

    /// The lost sentences of a change, and where the rewrite would have them.
    func lostSentences(at index: Int) -> SpokenWordAlignment.Change? {
        let change = changes[index]
        guard change.spoken.count >= Self.missingWordMinimum else { return nil }
        guard let lost = wholeSentences(at: index) else { return isLongPassage(change) ? change : nil }
        let sentences = sentences(in: lost.spoken)
        guard isBetweenSentences(lost.written.lowerBound),
              !mayBeInstruction(lost.spoken, sentenceCount: sentences.count),
              !isTakenBack(lost.spoken, sentences: sentences) else {
            return nil
        }
        return missingWords(in: lost).count >= Self.missingWordMinimum ? lost : nil
    }

    /// Whether the missing words say something, once it is known what kind of words they are.
    func saysSomething(_ lost: SpokenWordAlignment.Change, spoken: [RepairTaggedToken]) -> Bool {
        let missing = missingWords(in: lost)
        let contentWords = spoken[lost.spoken].filter { $0.isContentWord && missing.contains($0.token.normalized) }
        return Set(contentWords.map(\.root)).count >= Self.contentWordMinimum
    }

    private func isLongPassage(_ change: SpokenWordAlignment.Change) -> Bool {
        change.written.count * Self.longPassageShare <= change.spoken.count
            && missingWords(in: change).count >= Self.longPassage
            && change.spoken.dropFirst().contains(where: isBoundary)
            && !isTakenBack(change.spoken, sentences: [change.spoken])
    }

    // MARK: Whole sentences

    private func wholeSentences(at index: Int) -> SpokenWordAlignment.Change? {
        let change = changes[index]
        let spokenRange = change.spoken
        if change.written.isEmpty {
            // When the sentence next to the gap opens or closes with the same words, the gap may be off by them.
            return slides(ofChangeAt: index).first { isBoundary($0.spoken.lowerBound) && isBoundary($0.spoken.upperBound) }
        }
        // Part of the change is another version of what the rewrite says there, and only the rest is lost.
        if isBoundary(spokenRange.upperBound),
           let start = spokenRange.dropFirst().first(where: isBoundary) {
            return .init(
                spoken: start..<spokenRange.upperBound,
                written: change.written.upperBound..<change.written.upperBound
            )
        }
        if isBoundary(spokenRange.lowerBound),
           let end = spokenRange.dropFirst().last(where: isBoundary),
           spokenRange.upperBound - end <= change.written.count {
            return .init(
                spoken: spokenRange.lowerBound..<end,
                written: change.written.lowerBound..<change.written.lowerBound
            )
        }
        return nil
    }

    private func slides(ofChangeAt index: Int) -> [SpokenWordAlignment.Change] {
        let change = changes[index]
        let start = change.spoken.lowerBound
        let end = change.spoken.upperBound
        let earliest = max(index > 0 ? changes[index - 1].spoken.upperBound : 0, start - Self.reach)
        let latest = min(index + 1 < changes.count ? changes[index + 1].spoken.lowerBound : spoken.count, end + Self.reach)
        let later = (0..<latest - end).prefix { spoken[start + $0].normalized == spoken[end + $0].normalized }
        let earlier = (0..<start - earliest).prefix { spoken[start - 1 - $0].normalized == spoken[end - 1 - $0].normalized }
        return ([0] + later.map { $0 + 1 } + earlier.map { -$0 - 1 }).map { offset in
            .init(
                spoken: start + offset..<end + offset,
                written: change.written.lowerBound + offset..<change.written.upperBound + offset
            )
        }
    }

    /// Whether a sentence ends right before this dictated word.
    private func isBoundary(_ index: Int) -> Bool {
        guard index > 0, index < spoken.count else { return true }
        return WordSeparator.endsSentence(separator(before: index))
    }

    /// Whether the rewrite has room for a sentence before this word without cutting another one in two.
    private func isBetweenSentences(_ index: Int) -> Bool {
        guard index > 0, index < written.count else { return true }
        return WordSeparator.endsSentence(
            String(rewritten[written[index - 1].range.upperBound..<written[index].range.lowerBound])
        )
    }

    private func sentences(in range: Range<Int>) -> [Range<Int>] {
        var sentences: [Range<Int>] = []
        var start = range.lowerBound
        for index in range.dropFirst() where isBoundary(index) {
            sentences.append(start..<index)
            start = index
        }
        return sentences + [start..<range.upperBound]
    }

    private func separator(before index: Int) -> String {
        String(original[spoken[index - 1].range.upperBound..<spoken[index].range.lowerBound])
    }

    // MARK: Meant to go

    private func mayBeInstruction(_ range: Range<Int>, sentenceCount: Int) -> Bool {
        wording == .mayReword && sentenceCount <= Self.instructionLength
            && (range.lowerBound == 0 || range.upperBound == spoken.count)
    }

    /// Whether the speaker starts over after the lost words, or closes them with a short remark like the ones that
    /// take something back.
    private func isTakenBack(_ range: Range<Int>, sentences: [Range<Int>]) -> Bool {
        guard let last = sentences.last else { return false }
        let remark = last.dropFirst().last { separator(before: $0).contains { !$0.isWhitespace } }
        // List items are short without being remarks.
        let isListItem = last.lowerBound > 0 && WordSeparator.opensListLine(separator(before: last.lowerBound))
        return !isListItem && last.upperBound - (remark ?? last.lowerBound) <= Self.remarkLength
            || range.upperBound < spoken.count
            && sentences.contains { spoken[$0.lowerBound].normalized == spoken[range.upperBound].normalized }
    }

    private func missingWords(in lost: SpokenWordAlignment.Change) -> Set<String> {
        let reach = max(Self.reach, lost.spoken.count)
        let nearby = (lost.written.lowerBound - reach..<lost.written.upperBound + reach).clamped(to: written.indices)
        var missing = Set(spoken[lost.spoken].map(\.normalized)).subtracting(written[nearby].map(\.normalized))
        for change in changes { missing.subtract(written[change.written].map(\.normalized)) }
        return missing
    }
}
