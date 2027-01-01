import Foundation

/// English words that the bundled files do not spell out. They are still words, and must not be
/// taken for something misheard.
struct HashedWordList: Sendable {
    private let hashes: Set<UInt64>

    init(contentsOf url: URL) throws {
        let content = try String(contentsOf: url, encoding: .utf8)
        hashes = Set(content.split(whereSeparator: \.isNewline).compactMap { UInt64($0, radix: 16) })
    }

    func contains(_ normalizedWord: String) -> Bool {
        hashes.contains(WordHash.value(of: normalizedWord.utf8))
    }
}
