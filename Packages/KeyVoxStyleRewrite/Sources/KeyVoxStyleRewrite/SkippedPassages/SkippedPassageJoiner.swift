import Foundation

/// Puts skipped passages back into a rewrite, joined the way the dictated sentences were.
struct SkippedPassageJoiner {
    typealias Passage = SkippedPassageComparison.Passage

    private let comparison: SkippedPassageComparison
    private let rewrittenItems: RewrittenListItems

    init(comparison: SkippedPassageComparison) {
        self.comparison = comparison
        rewrittenItems = RewrittenListItems(text: comparison.rewritten, words: comparison.rewrittenWords)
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
        return openingMarks(before: first) + resumed + text[word.range.upperBound..<end]
    }

    /// What the rewrite wrote right in front of a word, such as a currency symbol, a quotation mark, or a bullet.
    private func openingMarks(before index: Int) -> String {
        if let bullet = rewrittenItems.bullet(before: index) { return String(bullet) }
        let start = index > 0 ? comparison.rewrittenWords[index - 1].range.upperBound : comparison.rewritten.startIndex
        let gap = comparison.rewritten[start..<comparison.rewrittenWords[index].range.lowerBound]
        guard index == 0 || gap.contains(where: \.isWhitespace) else {
            return String(gap.reversed().prefix(while: \.isCurrencySymbol).reversed())
        }
        return String(gap.reversed().prefix { !$0.isWhitespace }.reversed())
    }

    private func startsListItem(_ index: Int) -> Bool {
        rewrittenItems.bullet(before: index) != nil || rewrittenItems.isNumberMarker(index)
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
              !dictatedGap(before: skipped.lowerBound).contains(where: SentencePunctuation.isSentenceMark),
              canStartSentence(at: skipped.lowerBound) else {
            return ""
        }
        let keptWord = comparison.rewrittenWords[passage.rewritten.lowerBound - 1]
        return String(comparison.rewritten[keptWord.range.upperBound...].prefix(while: SentencePunctuation.isTerminator))
    }

    /// Whether the dictated words from `index` to the end of their sentence can be a sentence of their own.
    private func canStartSentence(at index: Int) -> Bool {
        let words = comparison.dictatedWords
        let end = (index + 1..<words.count).first { SentencePunctuation.endsSentence(in: dictatedGap(before: $0)) }
        let sentence = comparison.dictated[words[index].range.lowerBound..<words[(end ?? words.count) - 1].range.upperBound]
        return RepairTokenization.taggedTokens(in: String(sentence)).contains { $0.tag == .verb }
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
        // The rewrite brings its own opening marks, and starts a list item on a line of its own.
        let dictatedSpacing = gap.firstIndex(where: \.isWhitespace)
            .flatMap { first in gap.lastIndex(where: \.isWhitespace).map { gap[first...$0] } } ?? ""
        let spacing = startsListItem(passage.rewritten.upperBound) && !dictatedSpacing.contains(where: \.isNewline)
            ? "\n" : dictatedSpacing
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
