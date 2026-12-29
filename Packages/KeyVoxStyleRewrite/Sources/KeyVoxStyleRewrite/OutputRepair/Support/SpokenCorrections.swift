import Foundation
import KeyVoxLinguistics

/// Numbers the speaker replaced with the one said right after, and what the rewrite made of them.
struct SpokenCorrections {
    /// A correction the model carried out and also left standing, in the sentence after the number it replaced.
    struct HalfFinished: Sendable {
        /// Both dictated sentences as one, which tells the model that they belong together.
        let joinedSentences: String
        /// Where the rewrite has these sentences.
        let rewritten: Range<String.Index>
        /// The numbers the sentences have without the replaced one.
        fileprivate let remainingNumbers: [DictatedNumber]
        /// What the rewrite says in these sentences besides the correction and the numbers.
        fileprivate let remainingWords: [RepairWordToken]

        /// Whether only the correction is gone. Runs off the main actor, like finding it does.
        func isFinished(by replacement: String) async -> Bool {
            let tokens = DictatedNumber.joiningClockTimes(RepairTokenization.wordTokens(in: replacement), in: replacement)
            let numbers = DictatedNumber.all(in: tokens, text: replacement)
            return numbers.count == remainingNumbers.count && zip(numbers, remainingNumbers).allSatisfy { $0.agrees(with: $1) }
                && RepairMatching.matchOriginalTokens(remainingWords, to: tokens).count == remainingWords.count
        }
    }

    /// Words that keep the first number and turn the second one down.
    private static let negations: Set<String> = ["not", "never"]

    private let original: String
    private let rewritten: String
    private let tokens: [RepairWordToken]
    private let rewrittenTokens: [RepairWordToken]
    private let numbers: [DictatedNumber]
    private let written: [DictatedNumber]

    init(original: String, tokens: [RepairWordToken], rewritten: String, rewrittenTokens: [RepairWordToken]) {
        self.original = original
        self.rewritten = rewritten
        self.tokens = DictatedNumber.joiningClockTimes(tokens, in: original)
        self.rewrittenTokens = DictatedNumber.joiningClockTimes(rewrittenTokens, in: rewritten)
        numbers = DictatedNumber.all(in: self.tokens, text: original)
        written = numbers.count > 1 ? DictatedNumber.all(in: self.rewrittenTokens, text: rewritten) : []
    }

    // MARK: Carried out

    /// The dictation with every correction carried out that the rewrite carried out too.
    func settledOriginal() -> String {
        let corrections = zip(numbers, numbers.dropFirst()).filter { first, second in
            !written.contains(where: first.agrees) && written.contains(where: second.agrees)
        }
        guard !corrections.isEmpty else { return original }

        let matches = RepairMatching.matchOriginalTokens(tokens, to: rewrittenTokens)
        lazy var roles = roles()
        var edits: [NumberEvidenceRepairSupport.Edit] = []
        for (first, second) in corrections {
            guard let firstGap = gap(around: first.tokens, matches: matches),
                  let secondGap = gap(around: second.tokens, matches: matches),
                  // One gap holds both when the rewrite kept no word between them.
                  case let isOneGap = firstGap.dictated == secondGap.dictated,
                  isOneGap || firstGap.dictated.upperBound <= secondGap.dictated.lowerBound,
                  case let replacements = numbers(writtenIn: firstGap.written),
                  replacements.count == 1, replacements[0].agrees(with: second),
                  isOneGap || numbers(writtenIn: secondGap.written).isEmpty,
                  !turnsDown(second, after: first, roles: roles) else {
                continue
            }
            let unitIndex = second.tokens.upperBound
            let hasUnit = unitIndex < tokens.count && CurrencyUnits.unit(for: tokens[unitIndex].normalized) != nil
            let number = replacements[0].minutes == nil
                ? String(replacements[0].value)
                : String(rewritten[range(of: replacements[0].tokens, in: rewrittenTokens)])
            edits.append((range(of: first.tokens, in: tokens), number + (hasUnit ? " " + tokens[unitIndex].text : "")))
            edits.append((range(of: second.tokens.lowerBound..<(hasUnit ? unitIndex + 1 : unitIndex), in: tokens), ""))
        }
        return NumberEvidenceRepairSupport.applying(edits, to: original)
    }

    // MARK: Half finished

    /// Runs off the main actor because long dictations are compared here.
    static func halfFinished(original: String, rewritten: String) async -> [HalfFinished] {
        let tokens = RepairTokenization.wordTokens(in: original)
        guard DictatedNumber.mayBeSeveral(in: tokens) else { return [] }
        return SpokenCorrections(
            original: original,
            tokens: tokens,
            rewritten: rewritten,
            rewrittenTokens: RepairTokenization.wordTokens(in: rewritten)
        ).halfFinished()
    }

    private func halfFinished() -> [HalfFinished] {
        guard numbers.count > 1, written.count > 1 else { return [] }

        let matches = RepairMatching.matchOriginalTokens(tokens, to: rewrittenTokens)
        lazy var roles = roles()
        var found: [HalfFinished] = []
        for (first, second) in zip(numbers, numbers.dropFirst()) where !first.agrees(with: second) {
            guard let gap = gap(around: first.tokens, matches: matches),
                  let index = written.firstIndex(where: { gap.written.contains($0.tokens.lowerBound) }), index + 1 < written.count,
                  case let (replacement, repeated) = (written[index], written[index + 1]),
                  // Its minutes can be a mix of both times.
                  replacement.value == second.value, !replacement.agrees(with: first), repeated.agrees(with: second),
                  let joined = joinedSentences(from: first, to: second),
                  !namesSomething(before: second, from: joined.secondSentence, roles: roles),
                  case let writtenSentences = sentences(from: replacement, to: repeated, tokens: rewrittenTokens, text: rewritten),
                  isSameStretch(joined.tokens, writtenSentences, matches: matches),
                  !turnsDown(second, after: first, roles: roles) else {
                continue
            }
            let range = stretch(of: writtenSentences, tokens: rewrittenTokens, text: rewritten)
            guard found.last.map({ $0.rewritten.upperBound <= range.lowerBound }) ?? true else { continue }
            found.append(HalfFinished(
                joinedSentences: joined.text,
                rewritten: range,
                remainingNumbers: numbers.filter { joined.tokens.contains($0.tokens.lowerBound) && $0.tokens != first.tokens },
                remainingWords: remainingWords(in: writtenSentences, from: replacement, to: repeated)
            ))
        }
        return found
    }

    /// Whether the words leading to the number say what it belongs to, which makes them more than a correction.
    /// A comma ends what was only called out before the number.
    private func namesSomething(before number: DictatedNumber, from start: Int, roles: [String.Index: LexicalRole]) -> Bool {
        var index = number.tokens.lowerBound
        while index > start, !original[tokens[index - 1].range.upperBound..<tokens[index].range.lowerBound].contains(",") {
            index -= 1
            if roles[tokens[index].range.lowerBound] == .noun { return true }
        }
        return false
    }

    /// The words around a correction, without what it says again about the number.
    private func remainingWords(in sentences: Range<Int>, from replacement: DictatedNumber, to repeated: DictatedNumber) -> [RepairWordToken] {
        func words(_ range: Range<Int>) -> [RepairWordToken] {
            range.filter { index in
                !written.contains { $0.tokens.contains(index) } && !MeasureUnits.followsHour(rewrittenTokens[index].normalized)
            }.map { rewrittenTokens[$0] }
        }
        let correction = (replacement.tokens.upperBound..<repeated.tokens.lowerBound).last {
            startsSentence($0, tokens: rewrittenTokens, text: rewritten)
        } ?? repeated.tokens.lowerBound
        let corrected = words(sentences.lowerBound..<correction)
        let said = Set(corrected.map(\.normalized))
        return corrected + words(repeated.tokens.upperBound..<sentences.upperBound).filter { !said.contains($0.normalized) }
    }

    /// The sentences of two numbers in one, when the second number is in the sentence after the first.
    private func joinedSentences(
        from first: DictatedNumber,
        to second: DictatedNumber
    ) -> (tokens: Range<Int>, secondSentence: Int, text: String)? {
        let starts = (first.tokens.upperBound...second.tokens.lowerBound).filter { startsSentence($0, tokens: tokens, text: original) }
        guard starts.count == 1, let start = starts.first else { return nil }
        let between = tokens[start - 1].range.upperBound..<tokens[start].range.lowerBound
        guard original[between].allSatisfy({ SentencePunctuation.isTerminator($0) || $0 == " " }) else { return nil }

        let sentences = sentences(from: first, to: second, tokens: tokens, text: original)
        let range = stretch(of: sentences, tokens: tokens, text: original)
        let word = tokens[start]
        let opening = word.text.isCapitalizedAnywhere ? word.text : word.text.lowercasingFirstLetter()
        return (
            sentences,
            start,
            original[range.lowerBound..<between.lowerBound] + ", " + opening + original[word.range.upperBound..<range.upperBound]
        )
    }

    /// Whether both stretches come between the same words, so that one can stand for the other.
    private func isSameStretch(_ dictated: Range<Int>, _ written: Range<Int>, matches: [Int: Int]) -> Bool {
        let startsAlike = dictated.lowerBound == 0
            ? written.lowerBound == 0
            : matches[dictated.lowerBound - 1].map { $0 == written.lowerBound - 1 } ?? false
        let endsAlike = dictated.upperBound == tokens.count
            ? written.upperBound == rewrittenTokens.count
            : matches[dictated.upperBound].map { $0 == written.upperBound } ?? false
        return startsAlike && endsAlike
    }

    private func sentences(from first: DictatedNumber, to second: DictatedNumber, tokens: [RepairWordToken], text: String) -> Range<Int> {
        let start = (0...first.tokens.lowerBound).last { startsSentence($0, tokens: tokens, text: text) } ?? 0
        let end = (second.tokens.upperBound..<tokens.count).first { startsSentence($0, tokens: tokens, text: text) }
        return start..<(end ?? tokens.count)
    }

    private func startsSentence(_ index: Int, tokens: [RepairWordToken], text: String) -> Bool {
        guard index > 0 else { return true }
        let gap = text[tokens[index - 1].range.upperBound..<tokens[index].range.lowerBound]
        // An abbreviation such as the one after an hour has a point too.
        return SentencePunctuation.endsSentence(in: gap) && gap.contains(where: \.isWhitespace)
            && tokens[index].text.first?.isLowercase == false
    }

    /// The text of these words with the marks attached to its first and last one.
    private func stretch(of run: Range<Int>, tokens: [RepairWordToken], text: String) -> Range<String.Index> {
        let words = range(of: run, in: tokens)
        let before = text[..<words.lowerBound].reversed().prefix { !$0.isWhitespace }.count
        let after = text[words.upperBound...].prefix { !$0.isWhitespace }
        return text.index(words.lowerBound, offsetBy: -before)..<after.endIndex
    }

    // MARK: Support

    private func roles() -> [String.Index: LexicalRole] {
        RepairTokenization.taggedTokens(in: original).reduce(into: [:]) { $0[$1.token.range.lowerBound] = $1.tag }
    }

    private func turnsDown(_ second: DictatedNumber, after first: DictatedNumber, roles: [String.Index: LexicalRole]) -> Bool {
        var position = second.tokens.lowerBound - 1
        if let role = roles[tokens[position].range.lowerBound], [.conjunction, .preposition].contains(role) { return true }
        while position >= first.tokens.upperBound,
              original[tokens[position].range.upperBound..<tokens[position + 1].range.lowerBound].allSatisfy(\.isWhitespace) {
            if Self.negations.contains(tokens[position].normalized) { return true }
            position -= 1
        }
        return false
    }

    private func numbers(writtenIn range: Range<Int>) -> [DictatedNumber] {
        written.filter { range.contains($0.tokens.lowerBound) }
    }

    /// The unmatched words around a number, and the unmatched words the model wrote in their place.
    private func gap(around run: Range<Int>, matches: [Int: Int]) -> (dictated: Range<Int>, written: Range<Int>)? {
        guard run.allSatisfy({ matches[$0] == nil }) else { return nil }
        let left = (0..<run.lowerBound).last { matches[$0] != nil } ?? -1
        let writtenLeft = matches[left] ?? -1
        let right = (run.upperBound..<tokens.count).first { matches[$0] != nil }
        return (left + 1..<(right ?? tokens.count), writtenLeft + 1..<(right.flatMap { matches[$0] } ?? rewrittenTokens.count))
    }

    private func range(of run: Range<Int>, in tokens: [RepairWordToken]) -> Range<String.Index> {
        tokens[run.lowerBound].range.lowerBound..<tokens[run.upperBound - 1].range.upperBound
    }
}
