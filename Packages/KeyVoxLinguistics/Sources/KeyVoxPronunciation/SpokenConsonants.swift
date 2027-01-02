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
