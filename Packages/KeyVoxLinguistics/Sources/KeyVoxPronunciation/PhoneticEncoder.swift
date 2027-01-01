import Foundation

public struct PhoneticEncoder {
    public init() {}

    public func signature(for normalizedToken: String, lexicon: PronunciationLexiconProviding) -> String {
        let tokenVariants = DictionaryNumericTokens.tokenVariants(for: normalizedToken)
        if let numericSpelling = tokenVariants.last,
           numericSpelling != normalizedToken {
            if let knownNumericSpelling = lexicon.pronunciation(for: numericSpelling) {
                return knownNumericSpelling
            }
        }

        if let known = lexicon.pronunciation(for: normalizedToken) {
            return known
        }

        if let numericSpelling = tokenVariants.last,
           numericSpelling != normalizedToken {
            return fallbackSignature(for: numericSpelling)
        }

        return fallbackSignature(for: normalizedToken)
    }

    public func phraseSignature(for tokens: [String], lexicon: PronunciationLexiconProviding) -> String {
        tokens
            .map { signature(for: $0, lexicon: lexicon) }
            .joined(separator: " ")
    }

    public func scoringSignature(for normalizedToken: String, lexicon: PronunciationLexiconProviding) -> String {
        fallbackSignature(for: signature(for: normalizedToken, lexicon: lexicon))
    }

    public func scoringPhraseSignature(for tokens: [String], lexicon: PronunciationLexiconProviding) -> String {
        tokens
            .map { scoringSignature(for: $0, lexicon: lexicon) }
            .joined(separator: " ")
    }

    // Full-length scoring signature for comparisons that depend on a word's ending sounds.
    public func untruncatedScoringSignature(for normalizedToken: String, lexicon: PronunciationLexiconProviding) -> String {
        fallbackSignature(for: signature(for: normalizedToken, lexicon: lexicon), maximumLength: nil)
    }

    // Consonant phonemes of a lexicon pronunciation, using the same vowel classification as the signatures.
    // A vowel symbol that carries a consonant sound, such as an r-colored vowel, contributes that consonant.
    public func consonantPhonemes(inPronunciation pronunciation: String) -> [String] {
        pronunciation.components(separatedBy: PronunciationLexicon.phonemeSeparator).flatMap { phoneme -> [String] in
            let characters = Array(phoneme.lowercased())
            guard let firstCharacter = characters.first else { return [] }
            guard phoneticCode(for: firstCharacter) == "A" else { return [phoneme] }
            return characters.dropFirst().compactMap { character in
                guard let code = phoneticCode(for: character), code != "A" else { return nil }
                return String(character).uppercased()
            }
        }
    }

    // A signature starts with a vowel marker when the word starts with a vowel; every other code is a consonant.
    public func consonantCount(inScoringSignature signature: String) -> Int {
        signature.filter { $0 != "A" }.count
    }

    public func fallbackSignature(for token: String) -> String {
        fallbackSignature(for: token, maximumLength: Self.fallbackSignatureMaximumLength)
    }

    private static let fallbackSignatureMaximumLength = 8

    private func fallbackSignature(for token: String, maximumLength: Int?) -> String {
        guard !token.isEmpty else { return "" }

        let lowered = token.lowercased()
        let characters = Array(lowered)
        var output = ""
        var lastCode: Character?

        for index in characters.indices {
            let char = characters[index]
            let code = phoneticCode(for: char)
            guard let code else { continue }

            // Preserve the first non-empty code even if it is vowel-like.
            if output.isEmpty {
                output.append(code)
                lastCode = code
                continue
            }

            // Remove vowels and duplicate groups after first symbol.
            if code == "A" || code == lastCode {
                continue
            }

            output.append(code)
            lastCode = code

            if let maximumLength, output.count >= maximumLength {
                break
            }
        }

        return output.isEmpty ? lowered : output
    }

    private func phoneticCode(for character: Character) -> Character? {
        switch character {
        case "a", "e", "i", "o", "u", "y":
            return "A"
        case "b", "p":
            return "B"
        case "c", "k", "q", "g":
            return "K"
        case "d", "t":
            return "T"
        case "f", "v":
            return "F"
        case "j":
            return "J"
        case "l":
            return "L"
        case "m", "n":
            return "N"
        case "r":
            return "R"
        case "s", "z", "x":
            return "S"
        case "h", "w":
            return nil
        case "0"..."9":
            return character
        default:
            return nil
        }
    }
}
