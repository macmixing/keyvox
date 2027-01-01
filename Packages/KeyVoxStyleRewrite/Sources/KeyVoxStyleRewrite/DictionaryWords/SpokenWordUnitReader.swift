import Foundation

/// Reads a text as units, with the words of the given dictionary entries joined.
struct SpokenWordUnitReader {
    /// The units each entry is made of.
    private let entries: [String: [String]]
    /// The most words one number may take, or zero to leave numbers as they are.
    private let numberLength: Int

    init(entries: [String], numberLength: Int) {
        self.numberLength = numberLength
        self.entries = Dictionary(entries.map { entry in
            let units = Self.units(of: entry, numberLength: numberLength)
            return (units.joined(), units)
        }, uniquingKeysWith: { first, _ in first })
    }

    func key(of entry: String) -> String {
        Self.units(of: entry, numberLength: numberLength).joined()
    }

    func units(of tokens: ArraySlice<RepairWordToken>, in text: String) -> [SpokenWordUnit] {
        let units = Self.readingNumbers(in: tokens, longest: numberLength)
        var joined: [SpokenWordUnit] = []
        var index = 0
        while index < units.count {
            let entry = entry(at: index, in: units) ?? entryWithSign(at: index, in: units) { first, second in
                text[tokens[first].range.upperBound..<tokens[second].range.lowerBound]
            }
            joined.append(entry?.unit ?? units[index])
            index = (entry?.last ?? index) + 1
        }
        return joined
    }

    /// An entry by its letters, wherever the spaces are.
    private func entry(at start: Int, in units: [SpokenWordUnit]) -> (unit: SpokenWordUnit, last: Int)? {
        var found: (unit: SpokenWordUnit, last: Int)?
        var joined = ""
        for last in start..<units.count {
            joined += units[last].key
            let tokens = units[start].tokens.lowerBound..<units[last].tokens.upperBound
            if entries[joined] != nil {
                found = (SpokenWordUnit(key: joined, tokens: tokens), last)
            } else if found == nil, let ending = DictatedDictionaryWord.endings.first(where: {
                joined.hasSuffix($0) && entries[String(joined.dropLast($0.count))] != nil
            }) {
                let key = String(joined.dropLast(ending.count))
                found = (SpokenWordUnit(key: key, tokens: tokens, endingLength: ending.count), last)
            }
            guard entries.keys.contains(where: { $0.hasPrefix(joined) }) else { break }
        }
        return found
    }

    /// An entry with a sign in place of one of its inner words.
    private func entryWithSign(
        at start: Int,
        in units: [SpokenWordUnit],
        gap: (_ token: Int, _ nextToken: Int) -> Substring
    ) -> (unit: SpokenWordUnit, last: Int)? {
        for (key, words) in entries where words.count > 2 && words.first == units[start].key {
            var last = start
            var remaining = words.dropFirst()
            while let word = remaining.popFirst(), last + 1 < units.count {
                let next = units[last + 1]
                let hasSign = gap(units[last].tokens.upperBound - 1, next.tokens.lowerBound).contains(where: Self.isSign)
                guard let expected = hasSign ? remaining.popFirst() : word, next.key.hasPrefix(expected) else { break }
                let ending = String(next.key.dropFirst(expected.count))
                guard ending.isEmpty || remaining.isEmpty && DictatedDictionaryWord.endings.contains(ending) else { break }
                last += 1
                guard !remaining.isEmpty else {
                    let tokens = units[start].tokens.lowerBound..<next.tokens.upperBound
                    return (SpokenWordUnit(key: key, tokens: tokens, endingLength: ending.count), last)
                }
            }
        }
        return nil
    }

    private static func isSign(_ character: Character) -> Bool {
        !character.isWhitespace && !SentencePunctuation.isSentenceMark(character)
    }

    private static func units(of entry: String, numberLength: Int) -> [String] {
        readingNumbers(in: RepairTokenization.wordTokens(in: entry)[...], longest: numberLength).map(\.key)
    }

    private static func readingNumbers(in tokens: ArraySlice<RepairWordToken>, longest: Int) -> [SpokenWordUnit] {
        var units: [SpokenWordUnit] = []
        var index = tokens.startIndex
        while index < tokens.endIndex {
            let number = number(in: tokens[index..<min(tokens.endIndex, index + longest)])
            units.append(number ?? SpokenWordUnit(key: tokens[index].normalized, tokens: index..<index + 1))
            index = units[units.count - 1].tokens.upperBound
        }
        return units
    }

    /// The longest number that starts with the first word.
    private static func number(in tokens: ArraySlice<RepairWordToken>) -> SpokenWordUnit? {
        guard let first = tokens.first,
              RepairNumberParsing.canStartSpellOutIntegerParsing(first.normalized) else { return nil }
        for last in tokens.indices.reversed() {
            let words = Array(tokens[...last])
            if let value = SpokenWholeNumber.value(of: words.map(\.text)) ?? RepairNumberParsing.parsedConnectorNumberRun(words) {
                return SpokenWordUnit(key: String(value), tokens: tokens.startIndex..<last + 1)
            }
        }
        return nil
    }
}
