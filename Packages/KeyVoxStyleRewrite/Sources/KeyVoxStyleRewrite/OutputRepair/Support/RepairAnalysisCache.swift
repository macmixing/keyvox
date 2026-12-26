import Foundation
import KeyVoxLinguistics

/// Keeps the word roles found during one repair. Most repairs change nothing, so the next one asks about the same
/// text again, and finding the roles is the slow part.
final class RepairAnalysisCache: @unchecked Sendable {
    typealias Word = (role: LexicalRole?, lemma: String?)

    @TaskLocal static var current: RepairAnalysisCache?

    private let lock = NSLock()
    private var wordsByText: [String: [Word]] = [:]

    func words(in text: String, analyze: () -> [Word]) -> [Word] {
        lock.lock()
        defer { lock.unlock() }
        if let words = wordsByText[text] { return words }
        let words = analyze()
        wordsByText[text] = words
        return words
    }
}
