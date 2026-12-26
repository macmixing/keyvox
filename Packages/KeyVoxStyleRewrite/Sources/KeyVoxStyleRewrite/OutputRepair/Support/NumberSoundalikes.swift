import KeyVoxPronunciation

/// Finds the number word that sounds exactly like another word. The pronunciations are the ones dictation already
/// holds in memory, and nothing asks for them until a rewrite trades a number for another word.
enum NumberSoundalikes {
    private static let numberWordsByPronunciation: [String: String] = {
        let values = Array(1...19) + stride(from: 20, through: 90, by: 10)
        return values.reduce(into: [:]) { words, value in
            guard let word = RepairNumberParsing.spellOutString(for: value),
                  let pronunciation = PronunciationLexicon.shared.pronunciation(for: word) else {
                return
            }
            words[pronunciation] = word
        }
    }()

    static func numberWord(soundingLike token: RepairWordToken) -> String? {
        let word = DictionaryTextNormalization.normalizedToken(token.text.replacingOccurrences(of: "’", with: "'"))
        return PronunciationLexicon.shared.pronunciation(for: word).flatMap { numberWordsByPronunciation[$0] }
    }
}
