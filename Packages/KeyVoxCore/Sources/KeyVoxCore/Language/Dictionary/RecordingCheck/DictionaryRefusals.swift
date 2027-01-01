/// Words of a text that stay as they were heard, since the recording speaks against the entry the
/// matcher would put in their place.
struct DictionaryRefusals: Sendable, Equatable {
    static let none = DictionaryRefusals()

    /// The words and their neighbors, which tell them from the same words elsewhere in the text.
    struct Place: Sendable, Equatable {
        /// Nil at the edge of the text that was checked, which may be a part of a longer one.
        let wordBefore: String?
        let words: [String]
        let wordBehind: String?
    }

    private(set) var places: [Place] = []

    mutating func add(_ other: DictionaryRefusals) {
        places += other.places
    }

    /// Adds the words in `positions` of the normalized words of a text.
    mutating func add(_ positions: Range<Int>, of words: [String]) {
        places.append(Place(
            wordBefore: positions.lowerBound > 0 ? words[positions.lowerBound - 1] : nil,
            words: Array(words[positions]),
            wordBehind: positions.upperBound < words.count ? words[positions.upperBound] : nil
        ))
    }

    /// The positions in the normalized words of a text that stay as they are.
    func positions(in words: [String]) -> Set<Int> {
        var positions = Set<Int>()
        for place in places {
            for start in words.indices {
                let end = start + place.words.count
                guard end <= words.count, words[start..<end].elementsEqual(place.words),
                      place.wordBefore == nil || start > 0 && words[start - 1] == place.wordBefore,
                      place.wordBehind == nil || end < words.count && words[end] == place.wordBehind else { continue }
                positions.formUnion(start..<end)
            }
        }
        return positions
    }
}
