import Foundation

/// Writes a dictionary entry the way the user spelled it wherever a rewrite has the same spoken words in another way.
/// Only an entry the dictation holds can come back, and only in place of its own words.
struct DictionaryWordRepair {
    private let entries: [String]
    /// How the style writes an entry.
    private let styled: @Sendable (String) -> String

    init(entries: [String], styled: @escaping @Sendable (String) -> String = { $0 }) {
        self.entries = entries
        self.styled = styled
    }

    func repair(original: String, rewritten: String) -> String {
        guard !entries.isEmpty else { return rewritten }
        let dictatedTokens = RepairTokenization.wordTokens(in: original)
        let words = DictatedDictionaryWord.all(of: entries, in: original, tokens: dictatedTokens)
        guard !words.isEmpty else { return rewritten }

        let tokens = RepairTokenization.wordTokens(in: rewritten)
        let writtenUnits = rewrittenUnits(
            of: words,
            original: original,
            dictated: dictatedTokens,
            rewritten: rewritten,
            tokens: tokens
        )
        var repaired = rewritten
        for (word, unit) in writtenUnits.reversed() where !isReadAsOrdinaryWords(word, in: tokens[unit.tokens]) {
            let start = tokens[unit.tokens.lowerBound].range.lowerBound
            let gap = unit.tokens.lowerBound > 0 ? rewritten[tokens[unit.tokens.lowerBound - 1].range.upperBound..<start] : nil
            guard let edit = DictionaryWordSpelling(styled(word.entry))?.edit(
                at: start..<tokens[unit.tokens.upperBound - 1].range.upperBound,
                endingLength: unit.endingLength,
                isMidSentence: gap?.allSatisfy { $0 == " " || $0 == "," } == true,
                hasDictatedComma: original[dictatedTokens[word.tokens.upperBound - 1].range.upperBound...].first == ",",
                in: rewritten
            ) else { continue }
            repaired.replaceSubrange(edit.range, with: edit.text)
        }
        return repaired
    }

    /// Whether the rewrite has an entry of one word as several words without a capital. The model only does that to an
    /// entry the dictionary wrote over ordinary words.
    private func isReadAsOrdinaryWords(_ word: DictatedDictionaryWord, in written: ArraySlice<RepairWordToken>) -> Bool {
        word.tokens.count == 1 && written.count > 1 && written.allSatisfy { $0.text.allSatisfy(\.isLowercase) }
    }

    /// Each dictated entry that the rewrite still says, with its words there.
    private func rewrittenUnits(
        of words: [DictatedDictionaryWord],
        original: String,
        dictated: [RepairWordToken],
        rewritten: String,
        tokens: [RepairWordToken]
    ) -> [(word: DictatedDictionaryWord, unit: SpokenWordUnit)] {
        let numberLength = words
            .filter { dictated[$0.tokens].contains(where: SpokenWordUnit.saysNumber) }
            .map(\.tokens.count).max() ?? 0
        let reader = SpokenWordUnitReader(entries: words.map(\.entry), numberLength: numberLength)

        var dictatedUnits: [SpokenWordUnit] = []
        var wordPositions: [Int] = []
        var next = 0
        for word in words {
            dictatedUnits += reader.units(of: dictated[next..<word.tokens.lowerBound], in: original)
            wordPositions.append(dictatedUnits.count)
            dictatedUnits.append(SpokenWordUnit(key: reader.key(of: word.entry), tokens: word.tokens))
            next = word.tokens.upperBound
        }
        dictatedUnits += reader.units(of: dictated[next...], in: original)
        let rewrittenUnits = reader.units(of: tokens[...], in: rewritten)

        let matches = RepairMatching.matchOriginalTokens(
            dictatedUnits.map { comparable($0, in: dictated) },
            to: rewrittenUnits.map { comparable($0, in: tokens) }
        )
        return zip(words, wordPositions).compactMap { word, position in
            matches[position].map { (word, rewrittenUnits[$0]) }
        }
    }

    private func comparable(_ unit: SpokenWordUnit, in tokens: [RepairWordToken]) -> RepairWordToken {
        RepairWordToken(text: unit.key, normalized: unit.key, range: tokens[unit.tokens.lowerBound].range)
    }
}
