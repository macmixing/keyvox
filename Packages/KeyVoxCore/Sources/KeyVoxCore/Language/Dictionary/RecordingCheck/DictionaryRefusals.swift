/// Words of a text that stay as they were heard, since the recording speaks against the entry the
/// matcher would put in their place.
struct DictionaryRefusals: Sendable, Equatable {
    static let none = DictionaryRefusals(words: [], refused: [])

    private struct Place: Sendable, Equatable {
        let words: [String]
        /// How often the same words come before these in the text, which tells them apart even after
        /// other words changed.
        var earlierCount: Int
    }

    /// The normalized words of the text that was checked.
    private var checkedWords: [String]
    private var places: [Place]

    init(words: [String], refused: [Range<Int>]) {
        checkedWords = words
        places = refused.map { positions in
            let refusedWords = Array(words[positions])
            let starts = Self.starts(of: refusedWords, in: words)
            return Place(words: refusedWords, earlierCount: starts.count { $0 < positions.lowerBound })
        }
    }

    /// Adds those of the text that goes on behind this one.
    mutating func add(_ other: DictionaryRefusals) {
        let words = checkedWords + other.checkedWords
        places += other.places.map { place in
            var place = place
            place.earlierCount += Self.starts(of: place.words, in: words).count { $0 < checkedWords.count }
            return place
        }
        checkedWords = words
    }

    /// The positions in the normalized words of a text that stay as they are.
    func positions(in words: [String]) -> Set<Int> {
        var positions = Set<Int>()
        for place in places {
            let starts = Self.starts(of: place.words, in: words)
            guard let start = starts.dropFirst(place.earlierCount).first else { continue }
            positions.formUnion(start..<(start + place.words.count))
        }
        return positions
    }

    private static func starts(of part: [String], in words: [String]) -> [Int] {
        words.indices.filter { words[$0...].starts(with: part) }
    }
}
