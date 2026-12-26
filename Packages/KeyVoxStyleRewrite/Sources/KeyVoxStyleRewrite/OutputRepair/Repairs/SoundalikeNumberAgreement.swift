import Foundation

/// Speech recognition can write a number as a word that sounds the same, or the other way around. Where the model
/// put that right, this puts its word into the dictated text, so the number repairs see what was really said.
struct SoundalikeNumberAgreement {
    private typealias Gap = (dictated: Range<Int>, written: Range<Int>)
    private typealias Edit = (index: Int, word: String)

    func settled(original: String, rewritten: String) -> String {
        let dictated = RepairTokenization.wordTokens(in: original)
        let written = RepairTokenization.wordTokens(in: rewritten)
        guard tradesNumber(dictated, written) else { return original }

        let matches = RepairMatching.matchOriginalTokens(dictated, to: written)
        let context = SoundalikeNumberContext(dictatedText: original, writtenText: rewritten, sharedIndices: Set(matches.values))
        let edits = gaps(matches).flatMap { gap in
            heardAsWords(gap, dictated: dictated, written: written, original: original, rewritten: rewritten, context: context)
                + heardAsNumbers(gap, dictated: dictated, written: written, original: original)
        }
        return NumberEvidenceRepairSupport.applying(edits.map { (dictated[$0.index].range, $0.word) }, to: original)
    }

    /// Whether a number is only on one side. Most rewrites end here, before any words are lined up.
    private func tradesNumber(_ dictated: [RepairWordToken], _ written: [RepairWordToken]) -> Bool {
        var counts: [String: (count: Int, token: RepairWordToken)] = [:]
        for token in dictated { counts[token.normalized, default: (0, token)].count += 1 }
        for token in written { counts[token.normalized, default: (0, token)].count -= 1 }
        return counts.values.contains { $0.count != 0 && RepairNumberParsing.mayBeNumber($0.token) }
    }

    /// The words that differ between two words both texts share. The repairs only undo a number between two of those.
    private func gaps(_ matches: [Int: Int]) -> [Gap] {
        let matches = matches.sorted { $0.key < $1.key }
        return zip(matches, matches.dropFirst()).compactMap { left, right in
            guard left.key + 1 < right.key, left.value + 1 < right.value else { return nil }
            return (left.key + 1..<right.key, left.value + 1..<right.value)
        }
    }

    /// The dictated words with as many differing words before them, or after them, as the written word has.
    private func places(of index: Int, in range: Range<Int>, facing other: Range<Int>) -> [Int] {
        [other.lowerBound + index - range.lowerBound, other.upperBound - (range.upperBound - index)].filter(other.contains)
    }

    // MARK: Numbers heard as words

    /// Empty when a number was dictated here, since that one is the evidence, and when any number written here is not
    /// explained by a dictated word of its own.
    private func heardAsWords(
        _ gap: Gap,
        dictated: [RepairWordToken],
        written: [RepairWordToken],
        original: String,
        rewritten: String,
        context: SoundalikeNumberContext
    ) -> [Edit] {
        let numbers = gap.written.filter { RepairNumberParsing.mayBeNumber(written[$0]) }
        guard !numbers.isEmpty, !gap.dictated.contains(where: { RepairNumberParsing.mayBeNumber(dictated[$0]) }) else { return [] }

        var edits: [Edit] = []
        for number in numbers {
            guard standsAlone(number, in: written, text: rewritten),
                  let place = places(of: number, in: gap.written, facing: gap.dictated).first(where: { place in
                      !edits.contains { $0.index >= place } && standsAlone(place, in: dictated, text: original)
                  }),
                  let word = NumberSoundalikes.numberWord(soundingLike: dictated[place]),
                  let value = RepairNumberParsing.parsedSpellOutInteger(word),
                  [word, String(value)].contains(written[number].text.lowercased()),
                  isNew(word, value: value, dictated: dictated, written: written),
                  context.fitsNumber(at: number, heardAs: place) else {
                return []
            }
            edits.append((place, word))
        }
        return edits
    }

    /// Whether no number touches the word, since it could then be part of a longer one.
    private func standsAlone(_ index: Int, in tokens: [RepairWordToken], text: String) -> Bool {
        !touchesNumber(index, at: index - 1, in: tokens, text: text) && !touchesNumber(index, at: index + 1, in: tokens, text: text)
    }

    private func touchesNumber(_ index: Int, at neighbor: Int, in tokens: [RepairWordToken], text: String) -> Bool {
        guard tokens.indices.contains(neighbor), RepairNumberParsing.mayBeNumber(tokens[neighbor]) else { return false }
        let left = tokens[min(index, neighbor)], right = tokens[max(index, neighbor)]
        let separator = text[left.range.upperBound..<right.range.lowerBound]
        // Punctuation with a space next to it ends the number.
        return separator.allSatisfy(\.isWhitespace) || !separator.contains(where: \.isWhitespace)
    }

    /// Whether the number is written more often than it was dictated. Otherwise it was only moved.
    private func isNew(_ word: String, value: Int, dictated: [RepairWordToken], written: [RepairWordToken]) -> Bool {
        let forms = [word, String(value)]
        return written.filter { forms.contains($0.normalized) }.count > dictated.filter { forms.contains($0.normalized) }.count
    }

    // MARK: Words heard as numbers

    private func heardAsNumbers(
        _ gap: Gap,
        dictated: [RepairWordToken],
        written: [RepairWordToken],
        original: String
    ) -> [Edit] {
        gap.dictated.compactMap { index in
            guard RepairNumberParsing.mayBeNumber(dictated[index]),
                  // A number before it or a scale after it makes it part of a longer one.
                  !touchesNumber(index, at: index - 1, in: dictated, text: original),
                  index + 1 == dictated.count || !NumeralContext.isBareScale(dictated[index + 1]) else {
                return nil
            }
            return places(of: index, in: gap.dictated, facing: gap.written).lazy.map { written[$0] }.first { word in
                guard !RepairNumberParsing.mayBeNumber(word), let number = NumberSoundalikes.numberWord(soundingLike: word) else {
                    return false
                }
                return RepairNumberParsing.numericValue(for: dictated[index]) == RepairNumberParsing.parsedSpellOutInteger(number)
            }.map { (index, $0.text) }
        }
    }
}
