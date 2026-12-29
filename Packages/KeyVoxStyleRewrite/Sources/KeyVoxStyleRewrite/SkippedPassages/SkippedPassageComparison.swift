import Foundation

/// Finds the stretches of a dictation that its rewrite left out.
struct SkippedPassageComparison: Sendable {
    struct Passage: Equatable, Sendable {
        /// The dictated words that are missing.
        let dictated: Range<Int>
        /// The rewritten words standing in their place, usually none.
        let rewritten: Range<Int>
    }

    let dictated: String
    let rewritten: String
    let dictatedWords: [RepairWordToken]
    let rewrittenWords: [RepairWordToken]
    let passages: [Passage]

    private static let minimumMissingWords = 12
    private static let minimumUnrepeatedWords = 8
    private static let minimumUnrepeatedShare = 0.5
    /// Words of the surrounding text that still count as near by.
    private static let nearbyReach = 4

    /// Words a rewrite drops on purpose, or that say too little to show that something was lost.
    private static let fillerWords: Set<String> = [
        "um", "uh", "uhm", "hmm", "er", "like", "you", "know", "i", "mean", "so", "well", "yeah", "okay", "oh",
        "and", "just", "kind", "of", "sort", "a", "the", "to", "no", "wait", "sorry", "actually", "it", "its",
        "is", "that",
    ]
    private static let repeatedDigitWords: Set<String> = ["double", "triple"]

    /// Runs off the main actor because long dictations are compared here.
    static func make(dictated: String, rewritten: String) async -> SkippedPassageComparison {
        SkippedPassageComparison(dictated: dictated, rewritten: rewritten)
    }

    init(dictated: String, rewritten: String) {
        // A date the rewrite turned around would otherwise lose its day to a passage next to it.
        let dictated = DictatedNumberAgreement.settlingDates(original: dictated, rewritten: rewritten)
        self.dictated = dictated
        self.rewritten = rewritten
        dictatedWords = RepairTokenization.wordTokens(in: dictated)
        rewrittenWords = RepairTokenization.wordTokens(in: rewritten)
        passages = Self.passages(
            dictated: dictated,
            rewritten: rewritten,
            dictatedWords: dictatedWords,
            rewrittenWords: rewrittenWords
        )
    }

    private static func passages(
        dictated: String,
        rewritten: String,
        dictatedWords: [RepairWordToken],
        rewrittenWords: [RepairWordToken]
    ) -> [Passage] {
        let source = dictatedWords.map(\.normalized)
        let result = rewrittenWords.map(\.normalized)
        let boundaries = DictatedPassageBoundaries(text: dictated, words: dictatedWords)
        let changes = realigned(WordRunAlignment(source: source, result: result).changes(), source: source, boundaries: boundaries) {
            isSkipped($0, dictatedWords: dictatedWords, source: source, result: result)
        }
        let rewrittenItems = RewrittenListItems(text: rewritten, words: rewrittenWords)
        lazy var amounts = boundaries.amounts()

        var passages: [Passage] = []
        for (index, change) in changes.enumerated()
            where isSkipped(change, dictatedWords: dictatedWords, source: source, result: result) {
            let start = max(
                index > 0 ? changes[index - 1].source.upperBound : 0,
                passages.last?.dictated.upperBound ?? 0
            )
            let end = index + 1 < changes.count ? changes[index + 1].source.lowerBound : source.count
            var passage = Passage(dictated: change.source, rewritten: change.result)
            if keepsListMarker(at: passage, in: rewrittenItems, boundaries: boundaries) {
                // The dictated number is still there, as the marker of the list item the rewrite goes on with.
                passage = Passage(dictated: passage.dictated.dropLast(), rewritten: passage.rewritten.dropLast())
            }
            passage = boundaries.settled(passage, within: start..<end)
            if startsWithWrittenUnit(passage, amounts: amounts, boundaries: boundaries, rewritten: rewritten, words: rewrittenWords) {
                passage = Passage(dictated: passage.dictated.dropFirst(), rewritten: passage.rewritten)
            }
            passage = boundaries.extended(passage, over: amounts, before: changes[..<index], after: changes[(index + 1)...])
            if let previous = passages.last, previous.dictated.upperBound >= passage.dictated.lowerBound {
                passages.removeLast()
                passage = Passage(
                    dictated: min(previous.dictated.lowerBound, passage.dictated.lowerBound)
                        ..< max(previous.dictated.upperBound, passage.dictated.upperBound),
                    rewritten: min(previous.rewritten.lowerBound, passage.rewritten.lowerBound)
                        ..< max(previous.rewritten.upperBound, passage.rewritten.upperBound)
                )
            }
            passages.append(passage)
        }
        return passages
    }

    /// The words the rewrite went on with can also be found inside the passage, which cuts its first words off when the
    /// next word was rewritten too. They belong to the sentence that starts with them after the passage.
    private static func realigned(
        _ changes: [WordRunAlignment.Change],
        source: [String],
        boundaries: DictatedPassageBoundaries,
        isSkipped: (WordRunAlignment.Change) -> Bool
    ) -> [WordRunAlignment.Change] {
        changes.reduce(into: []) { realigned, change in
            guard let opening = realigned.last, opening.result.isEmpty, !change.result.isEmpty,
                  boundaries.startsSentence(opening.source.lowerBound), isSkipped(change),
                  case let kept = opening.source.upperBound..<change.source.lowerBound,
                  let start = change.source.dropLast(kept.count).last(where: {
                      boundaries.startsSentence($0) && source[$0..<$0 + kept.count] == source[kept]
                  }) else {
                realigned.append(change)
                return
            }
            realigned[realigned.count - 1] = .init(source: opening.source.lowerBound..<start, result: opening.result)
            realigned.append(.init(source: start + kept.count..<change.source.upperBound, result: change.result))
        }
    }

    private static func keepsListMarker(
        at passage: Passage,
        in items: RewrittenListItems,
        boundaries: DictatedPassageBoundaries
    ) -> Bool {
        guard let last = passage.dictated.last, let marker = passage.rewritten.last,
              boundaries.startsSentence(last), items.isNumberMarker(marker) else {
            return false
        }
        let spoken = boundaries.words[last]
        let value = RepairNumberParsing.numericValue(for: spoken) ?? RepairNumberParsing.parsedOrdinalInteger(spoken.text)
        return value == Int(items.words[marker].text)
    }

    /// Whether the first missing word is the unit of a price the rewrite kept with its currency symbol.
    private static func startsWithWrittenUnit(
        _ passage: Passage,
        amounts: [Range<Int>],
        boundaries: DictatedPassageBoundaries,
        rewritten: String,
        words: [RepairWordToken]
    ) -> Bool {
        let first = passage.dictated.lowerBound
        guard passage.rewritten.isEmpty, passage.rewritten.lowerBound > 0,
              let unit = CurrencyUnits.unit(for: boundaries.words[first].normalized),
              amounts.contains(where: { $0.lowerBound < first && $0.upperBound == first + 1 }) else {
            return false
        }
        let keptWord = words[passage.rewritten.lowerBound - 1]
        return WrittenPrice.all(in: rewritten).contains { $0.symbol == unit.symbol && $0.range.overlaps(keptWord.range) }
    }

    private static func isSkipped(
        _ change: WordRunAlignment.Change,
        dictatedWords: [RepairWordToken],
        source: [String],
        result: [String]
    ) -> Bool {
        let missing = change.source
        guard missing.count - change.result.count >= minimumMissingWords else { return false }

        // Stutters and self-corrections are said again close to where they were removed.
        let nearby = Set(
            source[max(0, missing.lowerBound - missing.count)..<missing.lowerBound]
                + source[missing.upperBound..<min(source.count, missing.upperBound + missing.count + nearbyReach)]
                + result[
                    max(0, change.result.lowerBound - nearbyReach)
                        ..< min(result.count, change.result.upperBound + nearbyReach)
                ]
        )
        let writtenInPlace = result[change.result].reduce(0) { $0 + $1.count }
        func evidence(among indices: [Int]) -> Int {
            let spelled = indices.filter { isSpelledOut(dictatedWords[$0]) }.count
            return indices.count - spelled + max(0, spelled - writtenInPlace)
        }

        let meaningful = missing.filter {
            !fillerWords.contains(source[$0]) && !isInsideNumber(at: $0, in: dictatedWords)
        }
        let meaningfulCount = evidence(among: meaningful)
        let unrepeatedCount = evidence(among: meaningful.filter { !nearby.contains(source[$0]) })
        return unrepeatedCount >= minimumUnrepeatedWords
            && Double(unrepeatedCount) >= minimumUnrepeatedShare * Double(meaningfulCount)
    }

    /// Number words and single letters. A rewrite turns these into digits and codes, which take at
    /// least one character for each word, so only the words beyond that many are really gone.
    private static func isSpelledOut(_ word: RepairWordToken) -> Bool {
        word.normalized.count == 1
            || word.normalized.contains(where: \.isNumber)
            || RepairNumberParsing.canStartSpellOutIntegerParsing(word.normalized)
    }

    /// Words that belong to a spoken number but leave no digit of their own.
    private static func isInsideNumber(at index: Int, in words: [RepairWordToken]) -> Bool {
        guard index + 1 < words.count, isSpelledOut(words[index + 1]) else { return false }
        return repeatedDigitWords.contains(words[index].normalized)
            || RepairNumberParsing.isSpellOutDecimalSeparator(words[index])
    }
}
