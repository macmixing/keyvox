import Foundation

public struct PronunciationLookup: Sendable {
    private let pronunciationsByWord: [String: String]

    public init(pronunciationsByWord: [String: String]) {
        self.pronunciationsByWord = pronunciationsByWord
    }

    public func pronunciation(for normalizedWord: String) -> String? {
        pronunciationsByWord[normalizedWord]
    }
}
