import Foundation

public struct PronunciationLookup: Sendable {
    private enum Storage {
        case dictionary([String: String])
        case table(PronunciationTable)
    }

    private let storage: Storage
    /// Words that are not in the storage, and sound the way their letters say.
    private let hashedWords: HashedWordList?

    public init(pronunciationsByWord: [String: String]) {
        self.init(storage: .dictionary(pronunciationsByWord))
    }

    init(table: PronunciationTable) {
        self.init(storage: .table(table))
    }

    private init(storage: Storage, hashedWords: HashedWordList? = nil) {
        self.storage = storage
        self.hashedWords = hashedWords
    }

    func adding(_ hashedWords: HashedWordList?) -> PronunciationLookup {
        PronunciationLookup(storage: storage, hashedWords: hashedWords)
    }

    public func pronunciation(for normalizedWord: String) -> String? {
        if let pronunciation = storedPronunciation(for: normalizedWord) { return pronunciation }
        guard let hashedWords, hashedWords.contains(normalizedWord) else { return nil }
        return PhoneticEncoder().fallbackSignature(for: normalizedWord)
    }

    private func storedPronunciation(for normalizedWord: String) -> String? {
        switch storage {
        case .dictionary(let pronunciationsByWord): pronunciationsByWord[normalizedWord]
        case .table(let table): table.pronunciation(for: normalizedWord)
        }
    }
}
