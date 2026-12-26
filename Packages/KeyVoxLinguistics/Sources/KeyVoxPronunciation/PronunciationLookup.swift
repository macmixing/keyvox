import Foundation

public struct PronunciationLookup: Sendable {
    private enum Storage {
        case dictionary([String: String])
        case table(PronunciationTable)
    }

    private let storage: Storage

    public init(pronunciationsByWord: [String: String]) {
        storage = .dictionary(pronunciationsByWord)
    }

    init(table: PronunciationTable) {
        storage = .table(table)
    }

    public func pronunciation(for normalizedWord: String) -> String? {
        switch storage {
        case .dictionary(let pronunciationsByWord): pronunciationsByWord[normalizedWord]
        case .table(let table): table.pronunciation(for: normalizedWord)
        }
    }
}
