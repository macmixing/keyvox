import Foundation

/// Rules that pronounce a word from its letters, for words the lexicon has no phonemes for. Each
/// gives the phonemes of one letter between its neighbors, and the widest rule that fits applies.
/// `Tools/Pronunciation/train_letter_sounds.py` learns them and describes the file.
public struct LetterSoundRules: Sendable {
    public static let shared = LetterSoundRules(
        contentsOf: KeyVoxPronunciationResources.url(named: "letter-sounds-v1", extension: "tsv")
    )
    /// How many letters the widest rule spans.
    public static let widestSpan = 9

    private static let lettersBeforeWidest = (widestSpan - 1) / 2
    private static let wordStart = UInt8(ascii: "^")
    private static let wordEnd = UInt8(ascii: "$")
    private static let phonemesPerLetter = 2

    /// A letter stands for up to two phonemes, kept as their numbers plus one.
    private let phonemesByRow: [UInt64: SIMD2<UInt8>]

    init(contentsOf url: URL?) {
        guard let url, let file = try? Data(contentsOf: url, options: .mappedIfSafe) else {
            #if DEBUG
            print("[LetterSoundRules] Missing letter-sounds-v1.tsv resource")
            #endif
            self.init(text: Data())
            return
        }
        self.init(text: file)
    }

    init(text: Data) {
        var rules: [UInt64: SIMD2<UInt8>] = [:]
        for line in text.split(separator: UInt8(ascii: "\n")) {
            guard let tab = line.firstIndex(of: UInt8(ascii: "\t")),
                  let row = Self.row(line[..<tab]) else { continue }
            let phonemes = String(decoding: line[line.index(after: tab)...], as: UTF8.self)
                .split(separator: PronunciationLexicon.phonemeSeparator)
                .compactMap { Phoneme(symbol: $0) }
            var packed = SIMD2<UInt8>()
            for (index, phoneme) in phonemes.prefix(Self.phonemesPerLetter).enumerated() {
                packed[index] = phoneme.rawValue + 1
            }
            rules[row] = packed
        }
        phonemesByRow = rules
    }

    /// The phonemes of a word written in the letters a to z. A narrower `widestSpan` reads each
    /// letter more plainly, as a name that does not follow the spelling of English words is often said.
    public func phonemes(for word: String, widestSpan: Int = widestSpan) -> [Phoneme] {
        let before = Self.lettersBeforeWidest
        let edge = before + 1
        let letters = [UInt8](repeating: Self.wordStart, count: before) + word.utf8
            + [UInt8](repeating: Self.wordEnd, count: edge)
        var phonemes: [Phoneme] = []
        for position in before..<(letters.count - edge) {
            for span in stride(from: min(widestSpan, Self.widestSpan), to: 0, by: -1) {
                let start = position - (span - 1) / 2
                guard let row = Self.row(letters[start..<(start + span)]),
                      let found = phonemesByRow[row] else { continue }
                for index in 0..<Self.phonemesPerLetter where found[index] > 0 {
                    guard let phoneme = Phoneme(rawValue: found[index] - 1) else { continue }
                    phonemes.append(phoneme)
                }
                break
            }
        }
        return phonemes
    }

    /// The letters and word edges of a rule in one number, or nil when a byte is neither.
    private static func row<Letters: Collection>(_ letters: Letters) -> UInt64? where Letters.Element == UInt8 {
        guard letters.count <= widestSpan else { return nil }
        var row: UInt64 = 0
        for letter in letters {
            let number: UInt8
            switch letter {
            case wordStart: number = 1
            case wordEnd: number = 2
            case UInt8(ascii: "a")...UInt8(ascii: "z"): number = letter - UInt8(ascii: "a") + 3
            default: return nil
            }
            row = row << 5 | UInt64(number)
        }
        return row
    }
}
