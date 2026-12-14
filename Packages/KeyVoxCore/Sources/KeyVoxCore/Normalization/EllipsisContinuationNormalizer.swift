import Foundation

struct EllipsisContinuationNormalizer {
    private static let continuationRegex = try? NSRegularExpression(
        pattern: #"(?:\.{3,}|…+)[\"'”’\)\]\}]*[ \t]*[\"'“”‘’\(\[\{]*([\p{L}][\p{L}\p{M}\p{N}_'’-]*)"#
    )

    private let casingPolicy = ContinuationCasingPolicy()

    /// Each ellipsis with the word after it whose casing this normalizer owns, as UTF-16 ranges
    /// in `text`.
    static func continuationRanges(in text: String) -> [NSRange] {
        guard let regex = continuationRegex else { return [] }
        let fullRange = NSRange(location: 0, length: (text as NSString).length)
        return regex.matches(in: text, options: [], range: fullRange).map(\.range)
    }

    func normalize(in text: String, dictionaryEntries: [DictionaryEntry]) -> String {
        guard let regex = Self.continuationRegex else { return text }

        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        let matches = regex.matches(in: text, options: [], range: fullRange)
        guard !matches.isEmpty else { return text }

        let mutable = NSMutableString(string: text)

        for match in matches.reversed() {
            let tokenRange = match.range(at: 1)
            let token = nsText.substring(with: tokenRange)
            guard token.first?.isUppercase == true,
                  !casingPolicy.preservesCapital(
                      of: token,
                      at: tokenRange,
                      in: text,
                      dictionaryEntries: dictionaryEntries
                  ),
                  let firstScalar = token.unicodeScalars.first else {
                continue
            }

            mutable.replaceCharacters(
                in: NSRange(location: tokenRange.location, length: String(firstScalar).utf16.count),
                with: String(firstScalar).lowercased()
            )
        }

        return mutable as String
    }
}
