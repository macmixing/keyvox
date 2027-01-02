/// What it costs for one phoneme to be heard as another, or to be missed or added.
/// Sounds made alike are mixed up most, so they cost least. Costs are whole thousandths, which
/// keeps them the same on every platform.
enum PhonemeCosts {
    static let whole: Int32 = 1000
    static let count = Phoneme.allCases.count

    /// The cost of each pair, by the first phoneme times `count` plus the second.
    static let substitutions: [Int32] = Phoneme.allCases.flatMap { first in
        Phoneme.allCases.map { second in substitution(first, second) }
    }
    static let gaps: [Int32] = Phoneme.allCases.map(gap)

    private struct Consonant {
        /// From the lips back to the throat.
        let place: Int32
        /// Stop, affricate, fricative, nasal, liquid, glide.
        let manner: Int32
        let isVoiced: Bool
    }

    private struct Vowel {
        /// How far the jaw opens, and how far back the tongue lies, in tenths of a step.
        let openness: Int32
        let backness: Int32
    }

    /// A vowel and the consonant that glides into it are close to the same sound.
    private static let nearVowels: [Phoneme: Phoneme] = [.w: .uw, .y: .iy, .r: .er]
    private static let nearVowelCost: Int32 = 300
    private static let vowelForConsonant: Int32 = 1100

    private static func substitution(_ first: Phoneme, _ second: Phoneme) -> Int32 {
        guard first != second else { return 0 }
        if let first = vowels[first], let second = vowels[second] {
            let steps = abs(first.openness - second.openness) + abs(first.backness - second.backness)
            return min(600, 150 + 12 * steps)
        }
        if let first = consonants[first], let second = consonants[second] {
            let manner = abs(first.manner - second.manner)
            return min(
                whole,
                100 + (first.isVoiced == second.isVoiced ? 0 : 120) + 120 * abs(first.place - second.place)
                    + (manner == 0 ? 0 : 300 + 100 * manner)
            )
        }
        return nearVowels[first] == second || nearVowels[second] == first ? nearVowelCost : vowelForConsonant
    }

    private static func gap(_ phoneme: Phoneme) -> Int32 {
        switch phoneme {
        case .ah, .y: 350
        case .hh: 400
        case .ih: 450
        case .w, .r: 550
        case .t, .d: 600
        default: phoneme.isVowel ? 600 : 800
        }
    }

    private static let consonants: [Phoneme: Consonant] = [
        .p: Consonant(place: 0, manner: 0, isVoiced: false), .b: Consonant(place: 0, manner: 0, isVoiced: true),
        .t: Consonant(place: 3, manner: 0, isVoiced: false), .d: Consonant(place: 3, manner: 0, isVoiced: true),
        .k: Consonant(place: 6, manner: 0, isVoiced: false), .g: Consonant(place: 6, manner: 0, isVoiced: true),
        .ch: Consonant(place: 4, manner: 1, isVoiced: false), .jh: Consonant(place: 4, manner: 1, isVoiced: true),
        .f: Consonant(place: 1, manner: 2, isVoiced: false), .v: Consonant(place: 1, manner: 2, isVoiced: true),
        .th: Consonant(place: 2, manner: 2, isVoiced: false), .dh: Consonant(place: 2, manner: 2, isVoiced: true),
        .s: Consonant(place: 3, manner: 2, isVoiced: false), .z: Consonant(place: 3, manner: 2, isVoiced: true),
        .sh: Consonant(place: 4, manner: 2, isVoiced: false), .zh: Consonant(place: 4, manner: 2, isVoiced: true),
        .m: Consonant(place: 0, manner: 3, isVoiced: true), .n: Consonant(place: 3, manner: 3, isVoiced: true),
        .ng: Consonant(place: 6, manner: 3, isVoiced: true),
        .l: Consonant(place: 3, manner: 4, isVoiced: true), .r: Consonant(place: 4, manner: 4, isVoiced: true),
        .w: Consonant(place: 0, manner: 5, isVoiced: true), .y: Consonant(place: 5, manner: 5, isVoiced: true),
        .hh: Consonant(place: 7, manner: 5, isVoiced: false),
    ]

    private static let vowels: [Phoneme: Vowel] = [
        .iy: Vowel(openness: 0, backness: 0), .ih: Vowel(openness: 10, backness: 5),
        .ey: Vowel(openness: 15, backness: 0), .eh: Vowel(openness: 25, backness: 5),
        .ae: Vowel(openness: 35, backness: 5), .aa: Vowel(openness: 40, backness: 25),
        .ao: Vowel(openness: 30, backness: 30), .ow: Vowel(openness: 20, backness: 35),
        .uh: Vowel(openness: 10, backness: 30), .uw: Vowel(openness: 0, backness: 35),
        .ah: Vowel(openness: 25, backness: 18), .er: Vowel(openness: 22, backness: 18),
        .ay: Vowel(openness: 32, backness: 12), .aw: Vowel(openness: 34, backness: 20),
        .oy: Vowel(openness: 20, backness: 22),
    ]
}
