import Foundation

/// Puts skipped passages back into a rewrite, joined the way the dictated sentences were.
struct SkippedPassageJoiner {
    typealias Passage = SkippedPassageComparison.Passage

    private let comparison: SkippedPassageComparison

    init(comparison: SkippedPassageComparison) {
        self.comparison = comparison
    }

    /// The passage as dictated, with any punctuation attached to its first and last word.
    func dictatedText(of passage: Passage) -> String {
        let before = dictatedGap(before: passage.dictated.lowerBound)
        let after = dictatedGap(before: passage.dictated.upperBound)
        let start = before.lastIndex(where: \.isWhitespace).map { before.index(after: $0) } ?? before.startIndex
        let end = after.firstIndex(where: \.isWhitespace) ?? after.endIndex
        return String(comparison.dictated[start..<end])
    }

    /// `replacements` holds one text for each passage, in order.
    func joined(with replacements: [String]) -> String {
        var output = ""
        var previous: Passage?

        for (passage, replacement) in zip(comparison.passages, replacements) {
            output += keptText(after: previous, upTo: passage)
            if output.isEmpty {
                output = replacement
            } else {
                output += separator(before: passage) + opening(replacement, of: passage)
            }
            output = closing(output, of: passage)
            previous = passage
        }
        return output + keptText(after: previous, upTo: nil)
    }

    // MARK: - Kept text

    private func keptText(after previous: Passage?, upTo next: Passage?) -> String {
        let text = comparison.rewritten
        let words = comparison.rewrittenWords
        let first = previous?.rewritten.upperBound ?? 0
        let last = next?.rewritten.lowerBound ?? words.count
        guard first < last else { return "" }

        let end = next == nil ? text.endIndex : words[last - 1].range.upperBound
        guard let previous else { return String(text[..<end]) }

        // The rewrite capitalized this word for the sentence it wrongly started here, or the reverse.
        let word = words[first]
        let startedSentence = first == 0
            || SentencePunctuation.endsSentence(in: text[words[first - 1].range.upperBound..<word.range.lowerBound])
        let startsSentence = SentencePunctuation.endsSentence(in: dictatedGap(before: previous.dictated.upperBound))
        let resumed = startedSentence == startsSentence
            ? word.text
            : word.text.matchingFirstLetterCase(of: comparison.dictatedWords[previous.dictated.upperBound].text)
        return resumed + text[word.range.upperBound..<end]
    }

    // MARK: - Joins

    /// The dictated punctuation and spacing between the word before the passage and the passage.
    private func separator(before passage: Passage) -> String {
        let gap = dictatedGap(before: passage.dictated.lowerBound)
        guard let lastSpace = gap.lastIndex(where: \.isWhitespace) else { return "" }
        return addedFinalMark(before: passage) + gap[...lastSpace]
    }

    /// The mark the rewrite ended a sentence with right before the passage, where the dictation has none.
    /// It means nothing when the passage ends on that same word: the rewrite then read on from the later one.
    private func addedFinalMark(before passage: Passage) -> String {
        let words = comparison.dictatedWords
        let skipped = passage.dictated
        guard skipped.lowerBound > 0, passage.rewritten.lowerBound > 0,
              words[skipped.lowerBound - 1].normalized != words[skipped.upperBound - 1].normalized,
              !dictatedGap(before: skipped.lowerBound).contains(where: SentencePunctuation.isSentenceMark) else {
            return ""
        }
        let keptWord = comparison.rewrittenWords[passage.rewritten.lowerBound - 1]
        return String(comparison.rewritten[keptWord.range.upperBound...].prefix(while: SentencePunctuation.isTerminator))
    }

    private func opening(_ replacement: String, of passage: Passage) -> String {
        guard let first = RepairTokenization.wordTokens(in: replacement).first else { return replacement }
        let dictatedWords = comparison.dictatedWords[passage.dictated]

        let recased: String
        if !addedFinalMark(before: passage).isEmpty {
            recased = first.text.capitalizingFirstLetter()
        } else if SentencePunctuation.endsSentence(in: dictatedGap(before: passage.dictated.lowerBound)) {
            let dictatedFirst = dictatedWords.first?.text ?? first.text
            recased = dictatedFirst.startsWithCapital ? first.text.capitalizingFirstLetter() : first.text
        } else if let sameWord = dictatedWords.first(where: { $0.normalized == first.normalized }) {
            recased = first.text.matchingFirstLetterCase(of: sameWord.text)
        } else {
            recased = first.text.isCapitalizedAnywhere ? first.text : first.text.lowercasingFirstLetter()
        }
        return replacement.replacingCharacters(in: first.range, with: recased)
    }

    /// Ends the text so far, whose last part is the passage, the way the dictation went on from there.
    private func closing(_ output: String, of passage: Passage) -> String {
        let hasFinalMark = SentencePunctuation.hasTerminatorAfterLastWord(output)
        guard passage.rewritten.upperBound < comparison.rewrittenWords.count else {
            let tail = comparison.rewrittenWords.last.map { comparison.rewritten[$0.range.upperBound...] } ?? ""
            return hasFinalMark ? output : output + tail
        }

        let gap = dictatedGap(before: passage.dictated.upperBound)
        let spacing = gap.firstIndex(where: \.isWhitespace).map { gap[$0...] } ?? ""
        if hasFinalMark, SentencePunctuation.endsSentence(in: gap) {
            return output + spacing
        }
        let marks = gap.prefix { !$0.isWhitespace }.filter(SentencePunctuation.isSentenceMark)
        return SentencePunctuation.removingTrailingMarks(from: output) + marks + spacing
    }

    /// Everything between the word before `index` and the word at `index`.
    private func dictatedGap(before index: Int) -> Substring {
        let text = comparison.dictated
        let words = comparison.dictatedWords
        let start = index > 0 ? words[index - 1].range.upperBound : text.startIndex
        let end = index < words.count ? words[index].range.lowerBound : text.endIndex
        return text[start..<end]
    }
}

private extension String {
    var startsWithCapital: Bool {
        first(where: \.isLetter)?.isUppercase == true
    }

    /// True for words whose capital has nothing to do with where a sentence starts.
    var isCapitalizedAnywhere: Bool {
        let letters = filter(\.isLetter)
        return letters.dropFirst().contains(where: \.isUppercase)
            || prefix(while: \.isLetter) == "I"
    }

    func matchingFirstLetterCase(of other: String) -> String {
        other.startsWithCapital ? capitalizingFirstLetter() : lowercasingFirstLetter()
    }

    func capitalizingFirstLetter() -> String {
        changingFirstLetter { $0.uppercased() }
    }

    func lowercasingFirstLetter() -> String {
        changingFirstLetter { $0.lowercased() }
    }

    private func changingFirstLetter(_ change: (Character) -> String) -> String {
        guard let index = firstIndex(where: \.isLetter) else { return self }
        return replacingCharacters(in: index...index, with: change(self[index]))
    }
}
