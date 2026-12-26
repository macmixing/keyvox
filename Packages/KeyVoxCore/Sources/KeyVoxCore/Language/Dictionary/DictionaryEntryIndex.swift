import Foundation

/// The compiled entries with one token count, and the keys that find them without scoring each one.
/// Every lookup returns entries in dictionary order, because the first of equally scored entries wins.
struct DictionaryEntryIndex {
    typealias Entry = DictionaryMatcher.CompiledEntry

    let entries: [Entry]
    private var positionsByPhrase: DictionaryEntryPositions
    private var positionsByPhonetic: DictionaryEntryPositions
    private var positionsByStylizedFallback = DictionaryEntryPositions(minimumCapacity: 0)
    // A one-token entry's only token is one of its phrases, so these stay empty for one-token entries.
    private var positionsByFirstToken = DictionaryEntryPositions(minimumCapacity: 0)
    private var positionsByLastToken = DictionaryEntryPositions(minimumCapacity: 0)

    init(entries: [Entry]) {
        self.entries = entries
        positionsByPhrase = DictionaryEntryPositions(minimumCapacity: entries.count)
        positionsByPhonetic = DictionaryEntryPositions(minimumCapacity: entries.count)

        for (position, entry) in entries.enumerated() {
            for phrase in entry.matchingNormalizedPhrases {
                positionsByPhrase.insert(position, for: phrase)
            }
            positionsByPhonetic.insert(position, for: entry.phoneticPhrase)
            if let stylizedFallback = entry.stylizedFallbackPhonetic {
                positionsByStylizedFallback.insert(position, for: stylizedFallback)
            }
            if entry.tokens.count > 1, let first = entry.tokens.first, let last = entry.tokens.last {
                positionsByFirstToken.insert(position, for: first)
                positionsByLastToken.insert(position, for: last)
            }
        }
    }

    func containsPhrase(_ normalizedPhrase: String) -> Bool {
        positionsByPhrase.contains(normalizedPhrase)
    }

    func entries(
        withAnyPhrase phrases: [String],
        orPhonetic isIncludedPhonetic: (String) -> Bool,
        orStylizedFallback isIncludedStylizedFallback: (String) -> Bool
    ) -> [Entry] {
        var positions: [Int] = []
        for phrase in phrases {
            positionsByPhrase.append(positionsFor: phrase, to: &positions)
        }
        positionsByPhonetic.append(positionsWhere: isIncludedPhonetic, to: &positions)
        positionsByStylizedFallback.append(positionsWhere: isIncludedStylizedFallback, to: &positions)
        return entries(at: positions)
    }

    func entries(withAnyFirstToken tokens: [String]) -> [Entry] {
        var positions: [Int] = []
        for token in tokens {
            positionsByFirstToken.append(positionsFor: token, to: &positions)
            positionsByPhrase.append(positionsFor: token, to: &positions)
        }
        return entries(at: positions).filter { entry in tokens.contains(entry.tokens[0]) }
    }

    /// Entries of two or more tokens whose last token ends `word` and is shorter than it.
    func entries(withLastTokenEnding word: String) -> [Entry] {
        var positions: [Int] = []
        for start in word.unicodeScalars.indices.dropFirst() {
            positionsByLastToken.append(positionsFor: String(word[start...]), to: &positions)
        }
        return entries(at: positions)
    }

    private func entries(at positions: [Int]) -> [Entry] {
        guard positions.count > 1 else { return positions.map { entries[$0] } }

        var ordered: [Entry] = []
        var previous: Int?
        for position in positions.sorted() where position != previous {
            ordered.append(entries[position])
            previous = position
        }
        return ordered
    }
}
