/// The consonants that tell words apart when they are heard: without voicing, without the glides and
/// "h" that come and go between vowels, without an "r" that only colors the vowel before it, and
/// with a consonant that ends one word and begins the next heard once.
public struct SpokenConsonants: Equatable {
    private let consonants: [Phoneme]

    public init(_ phonemes: [Phoneme]) {
        var consonants: [Phoneme] = []
        var previous: Phoneme?
        for index in phonemes.indices {
            let next = index + 1 < phonemes.count ? phonemes[index + 1] : nil
            let onlyColorsVowel = phonemes[index] == .r && index > 0 && next?.isVowel != true
            let consonant = onlyColorsVowel ? nil : Self.merged(phonemes[index])
            if let consonant, consonant != previous { consonants.append(consonant) }
            previous = consonant
        }
        self.consonants = consonants
    }

    /// Whether these consonants are all in `other`, in the same order.
    public func areWithin(_ other: SpokenConsonants) -> Bool {
        var rest = consonants[...]
        for consonant in other.consonants where consonant == rest.first { rest.removeFirst() }
        return rest.isEmpty
    }

    /// How many of the consonants are others, missing, or added in `other`, as a share of the longer side.
    public func differingShare(from other: SpokenConsonants) -> Double {
        let longer = max(consonants.count, other.consonants.count)
        guard longer > 0 else { return 0 }
        var distances = Array(0...other.consonants.count)
        for consonant in consonants {
            var diagonal = distances[0]
            distances[0] += 1
            for (position, counterpart) in other.consonants.enumerated() {
                let replaced = diagonal + (consonant == counterpart ? 0 : 1)
                diagonal = distances[position + 1]
                distances[position + 1] = min(replaced, diagonal + 1, distances[position] + 1)
            }
        }
        return Double(distances[other.consonants.count]) / Double(longer)
    }

    /// The consonant that stands for all those heard alike, or nil when it is often not heard at all.
    private static func merged(_ phoneme: Phoneme) -> Phoneme? {
        switch phoneme {
        case .w, .y, .hh: nil
        case .b: .p
        case .d: .t
        case .g: .k
        case .jh: .ch
        case .v: .f
        case .dh: .th
        case .z: .s
        case .zh: .sh
        case .ng: .n
        default: phoneme.isVowel ? nil : phoneme
        }
    }
}
