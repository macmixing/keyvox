import Foundation

/// English words that the bundled files do not spell out. They are still words, and must not be
/// taken for something misheard. Only the word itself opens its pronunciation.
struct HashedWordList: Sendable {
    private let hiddenPronunciations: [UInt64: [UInt8]]

    /// Each line is a word's hash, a tab, and its hidden pronunciation, both in hexadecimal digits.
    init(contentsOf url: URL) throws {
        let content = try String(contentsOf: url, encoding: .utf8)
        let lines = content.split(whereSeparator: \.isNewline).compactMap { line -> (UInt64, [UInt8])? in
            let fields = line.split(separator: "\t")
            guard fields.count == 2, let hash = UInt64(fields[0], radix: 16) else { return nil }
            return (hash, Self.bytes(ofHexadecimal: fields[1]))
        }
        hiddenPronunciations = Dictionary(lines, uniquingKeysWith: { first, _ in first })
    }

    func contains(_ normalizedWord: String) -> Bool {
        hiddenPronunciations[WordHash.value(of: normalizedWord.utf8)] != nil
    }

    func pronunciation(for normalizedWord: String) -> String? {
        let word = normalizedWord.utf8
        guard let hidden = hiddenPronunciations[WordHash.value(of: word)] else { return nil }
        let bytes = hidden.enumerated().map { index, byte in
            byte ^ UInt8(truncatingIfNeeded: WordHash.value(of: Array(word) + [UInt8(index)]) >> 32)
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func bytes(ofHexadecimal digits: Substring) -> [UInt8] {
        let values = digits.compactMap(\.hexDigitValue)
        return stride(from: 0, to: values.count - 1, by: 2).map { UInt8(values[$0] * 16 + values[$0 + 1]) }
    }
}
