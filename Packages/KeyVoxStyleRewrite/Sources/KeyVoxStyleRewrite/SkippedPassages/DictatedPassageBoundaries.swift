import Foundation

/// Chooses where a skipped passage starts and ends in the dictated text.
struct DictatedPassageBoundaries {
    typealias Passage = SkippedPassageComparison.Passage

    let text: String
    let words: [RepairWordToken]

    /// When the words around a gap repeat, the gap can sit in more than one place and still leave the
    /// same rewrite. This picks the place that lines up best with whole sentences, and never cuts
    /// through something written without spaces. `bounds` covers the words the rewrite kept around it.
    func settled(_ passage: Passage, within bounds: Range<Int>) -> Passage {
        var lower = passage.dictated.lowerBound
        var upper = passage.dictated.upperBound

        if passage.rewritten.isEmpty {
            let shift = bestShift(of: passage.dictated, within: bounds)
            lower += shift
            upper += shift
        }
        while lower > bounds.lowerBound, !hasSpace(beforeWord: lower) { lower -= 1 }
        while upper < bounds.upperBound, !hasSpace(beforeWord: upper) { upper += 1 }

        return Passage(
            dictated: lower..<upper,
            rewritten: (passage.rewritten.lowerBound + lower - passage.dictated.lowerBound)
                ..< (passage.rewritten.upperBound + upper - passage.dictated.upperBound)
        )
    }

    /// The words of every number said with what it counts in, such as a price with its cents.
    func amounts() -> [Range<Int>] {
        SpokenNumber.all(in: text).compactMap { amount in
            guard let first = words.firstIndex(where: { $0.range.overlaps(amount.range) }),
                  let last = words.lastIndex(where: { $0.range.overlaps(amount.range) }) else {
                return nil
            }
            return first..<(last + 1)
        }
    }

    /// Takes in the rest of an amount the passage would cut in two, since neither half means anything alone.
    /// `earlier` and `later` are the other changes, which show what the rewrite holds for the words taken in.
    func extended(
        _ passage: Passage,
        over amounts: [Range<Int>],
        before earlier: ArraySlice<WordRunAlignment.Change>,
        after later: ArraySlice<WordRunAlignment.Change>
    ) -> Passage {
        var (lower, upper) = (passage.dictated.lowerBound, passage.dictated.upperBound)
        var (rewrittenLower, rewrittenUpper) = (passage.rewritten.lowerBound, passage.rewritten.upperBound)

        if let amount = amounts.first(where: { $0.lowerBound < lower && lower < $0.upperBound }) {
            while lower > amount.lowerBound {
                if let change = earlier.last(where: { $0.source.upperBound == lower && $0.result.upperBound == rewrittenLower }) {
                    (lower, rewrittenLower) = (change.source.lowerBound, change.result.lowerBound)
                    guard change.source.isEmpty else { continue }
                }
                lower -= 1
                rewrittenLower -= 1
            }
        }
        if let amount = amounts.first(where: { $0.lowerBound < upper && upper < $0.upperBound }) {
            while upper < amount.upperBound {
                if let change = later.first(where: { $0.source.lowerBound == upper && $0.result.lowerBound == rewrittenUpper }) {
                    (upper, rewrittenUpper) = (change.source.upperBound, change.result.upperBound)
                    guard change.source.isEmpty else { continue }
                }
                upper += 1
                rewrittenUpper += 1
            }
        }
        return Passage(dictated: lower..<upper, rewritten: rewrittenLower..<rewrittenUpper)
    }

    func startsSentence(_ index: Int) -> Bool {
        index == 0 || SentencePunctuation.endsSentence(in: gap(beforeWord: index))
    }

    private func bestShift(of passage: Range<Int>, within bounds: Range<Int>) -> Int {
        var best = (shift: 0, fit: fit(of: passage, shiftedBy: 0))
        func consider(_ shift: Int) {
            let fit = fit(of: passage, shiftedBy: shift)
            if fit > best.fit { best = (shift, fit) }
        }

        var shift = 0
        while passage.lowerBound + shift > bounds.lowerBound,
              words[passage.lowerBound + shift - 1].normalized == words[passage.upperBound + shift - 1].normalized {
            shift -= 1
            consider(shift)
        }
        shift = 0
        while passage.upperBound + shift < bounds.upperBound,
              words[passage.lowerBound + shift].normalized == words[passage.upperBound + shift].normalized {
            shift += 1
            consider(shift)
        }
        return best.shift
    }

    private func fit(of passage: Range<Int>, shiftedBy shift: Int) -> Int {
        strength(beforeWord: passage.lowerBound + shift) + strength(beforeWord: passage.upperBound + shift)
    }

    private func strength(beforeWord index: Int) -> Int {
        guard words.indices.contains(index), index > 0 else { return 2 }
        let gap = gap(beforeWord: index)
        if gap.contains(where: \.isNewline) { return 2 }
        return SentencePunctuation.endsSentence(in: gap) ? 1 : 0
    }

    private func hasSpace(beforeWord index: Int) -> Bool {
        guard words.indices.contains(index), index > 0 else { return true }
        return gap(beforeWord: index).contains(where: \.isWhitespace)
    }

    private func gap(beforeWord index: Int) -> Substring {
        text[words[index - 1].range.upperBound..<words[index].range.lowerBound]
    }
}
