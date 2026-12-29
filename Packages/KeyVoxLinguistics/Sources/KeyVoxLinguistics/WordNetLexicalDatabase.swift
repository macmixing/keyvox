import Foundation

/// Optional lexical evidence loaded from an unmodified Princeton WordNet index.
/// Asset installation and ownership remain the host's responsibility.
struct WordNetLexicalDatabase: Sendable {
    enum Failure: Error { case missingIndex(String) }

    private let nouns: Set<String>
    private let verbs: Set<String>
    private let adjectives: Set<String>
    private let adverbs: Set<String>
    private let irregularNouns: [String: String]
    private let irregularVerbs: [String: String]

    /// The endings WordNet's own lookup takes off a word, with what it puts in their place.
    private static let nounEndings = [
        ("s", ""), ("ses", "s"), ("xes", "x"), ("zes", "z"), ("ches", "ch"), ("shes", "sh"), ("men", "man"), ("ies", "y"),
    ]
    private static let verbEndings = [
        ("s", ""), ("ies", "y"), ("es", "e"), ("es", ""), ("ed", "e"), ("ed", ""), ("ing", "e"), ("ing", ""),
    ]

    init(directory: URL) throws {
        nouns = try Self.loadIndex(named: "index.noun", from: directory)
        verbs = try Self.loadIndex(named: "index.verb", from: directory)
        adjectives = try Self.loadIndex(named: "index.adj", from: directory)
        adverbs = try Self.loadIndex(named: "index.adv", from: directory)
        irregularNouns = Self.loadIrregularForms(named: "noun.exc", from: directory)
        irregularVerbs = Self.loadIrregularForms(named: "verb.exc", from: directory)
    }

    func roles(for word: String) -> [LexicalRole] {
        let normalized = word.lowercased()
        var roles: [LexicalRole] = []
        if nouns.contains(normalized) { roles.append(.noun) }
        if verbs.contains(normalized) { roles.append(.verb) }
        if adjectives.contains(normalized) { roles.append(.adjective) }
        if adverbs.contains(normalized) { roles.append(.adverb) }
        return roles
    }

    /// The form a dictionary lists the word under, or nil when the word is not known in that role.
    func baseForm(of word: String, as role: LexicalRole?) -> String? {
        let normalized = word.lowercased()
        switch role {
        case .noun:
            return Self.baseForm(of: normalized, irregular: irregularNouns, endings: Self.nounEndings, known: nouns)
        case .verb:
            return Self.baseForm(of: normalized, irregular: irregularVerbs, endings: Self.verbEndings, known: verbs)
        case .adjective:
            return adjectives.contains(normalized) ? normalized : nil
        case .adverb:
            return adverbs.contains(normalized) ? normalized : nil
        case .pronoun, .determiner, .particle, .preposition, .conjunction, .interjection:
            return normalized
        default:
            return nil
        }
    }

    private static func baseForm(
        of word: String,
        irregular: [String: String],
        endings: [(String, String)],
        known: Set<String>
    ) -> String? {
        if let base = irregular[word] { return base }
        if known.contains(word) { return word }
        return endings.lazy
            .filter { word.hasSuffix($0.0) }
            .map { word.dropLast($0.0.count) + $0.1 }
            .first(where: known.contains)
    }

    /// Hosts that install only the indexes still get every regular form.
    private static func loadIrregularForms(named name: String, from directory: URL) -> [String: String] {
        guard let contents = try? String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8) else {
            return [:]
        }
        let forms = contents.split(separator: "\n").compactMap { line -> (String, String)? in
            let words = line.split(separator: " ")
            guard words.count > 1, !line.contains("_") else { return nil }
            return (String(words[0]), String(words[1]))
        }
        return Dictionary(forms, uniquingKeysWith: { first, _ in first })
    }

    private static func loadIndex(named name: String, from directory: URL) throws -> Set<String> {
        let url = directory.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url),
              let contents = String(data: data, encoding: .utf8) else {
            throw Failure.missingIndex(name)
        }
        return Set(contents.split(separator: "\n").compactMap { line -> String? in
            guard let first = line.first, !first.isWhitespace else { return nil }
            guard let lemma = line.split(separator: " ", maxSplits: 1).first,
                  !lemma.contains("_") else { return nil }
            return String(lemma)
        })
    }
}
