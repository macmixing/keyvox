import Foundation

public protocol PronunciationLexiconProviding: AnyObject {
    func pronunciation(for normalizedWord: String) -> String?
    func isCommonWord(_ normalizedWord: String) -> Bool
}

public final class PronunciationLexicon: PronunciationLexiconProviding, Sendable {
    public static let shared = PronunciationLexicon(
        pronunciationLookup: loadPronunciations().adding(loadHashedWords()),
        commonWords: loadCommonWords()
    )
    /// Joins the phonemes inside each pronunciation in the lexicon resource.
    public static let phonemeSeparator = "-"

    public let pronunciationLookup: PronunciationLookup
    private let commonWords: Set<String>

    init(pronunciationLookup: PronunciationLookup, commonWords: Set<String>) {
        self.pronunciationLookup = pronunciationLookup
        self.commonWords = commonWords
    }

    // Keep teardown explicit to avoid synthesized deinit runtime issues in test host.
    deinit {}

    public func pronunciation(for normalizedWord: String) -> String? {
        pronunciationLookup.pronunciation(for: normalizedWord)
    }

    public func isCommonWord(_ normalizedWord: String) -> Bool {
        commonWords.contains(normalizedWord)
    }

    static func loadPronunciations(
        from url: URL? = KeyVoxPronunciationResources.url(named: "lexicon-v1", extension: "tsv")
    ) -> PronunciationLookup {
        guard let url else {
            #if DEBUG
            print("[PronunciationLexicon] Missing lexicon-v1.tsv resource")
            #endif
            return PronunciationLookup(pronunciationsByWord: [:])
        }

        if let table = PronunciationTable(contentsOf: url) {
            return PronunciationLookup(table: table)
        }

        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            var map: [String: String] = [:]

            content.enumerateLines { line, _ in
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { return }

                let pieces = trimmed.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: true)
                guard pieces.count == 2 else { return }

                let rawWord = String(pieces[0]).trimmingCharacters(in: .whitespacesAndNewlines)
                let signature = String(pieces[1]).trimmingCharacters(in: .whitespacesAndNewlines)

                guard !rawWord.isEmpty, !signature.isEmpty else { return }
                let normalized = DictionaryTextNormalization.normalizedToken(rawWord)
                guard !normalized.isEmpty else { return }

                map[normalized] = signature
            }

            return PronunciationLookup(pronunciationsByWord: map)
        } catch {
            #if DEBUG
            print("[PronunciationLexicon] Failed to load lexicon-v1.tsv: \(error)")
            #endif
            return PronunciationLookup(pronunciationsByWord: [:])
        }
    }

    private static func loadHashedWords() -> HashedWordList? {
        guard let url = KeyVoxPronunciationResources.url(named: "hashed-words-v1", extension: "tsv"),
              let hashedWords = try? HashedWordList(contentsOf: url) else {
            #if DEBUG
            print("[PronunciationLexicon] Missing hashed-words-v1.tsv resource")
            #endif
            return nil
        }
        return hashedWords
    }

    private static func loadCommonWords() -> Set<String> {
        guard let url = KeyVoxPronunciationResources.url(
            named: "common-words-v1",
            extension: "txt"
        ) else {
            #if DEBUG
            print("[PronunciationLexicon] Missing common-words-v1.txt resource")
            #endif
            return []
        }

        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            var loadedWords = Set<String>()

            content.enumerateLines { line, _ in
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { return }

                let normalized = DictionaryTextNormalization.normalizedToken(trimmed)
                guard !normalized.isEmpty else { return }
                loadedWords.insert(normalized)
            }

            return loadedWords
        } catch {
            #if DEBUG
            print("[PronunciationLexicon] Failed to load common-words-v1.txt: \(error)")
            #endif
            return []
        }
    }
}
