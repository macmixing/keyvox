import Foundation

/// Words that are mostly about money, which show that a number near them is money. The list comes from WordNet's
/// definitions, written by `Tools/Models/wordnet-3.0/write_money_words.py`.
enum MoneyWords {
    private static let words: Set<Substring> = {
        guard let url = Bundle.module.url(forResource: "money_words", withExtension: "txt"),
              let contents = try? String(contentsOf: url, encoding: .utf8) else {
            return []
        }
        return Set(contents.split(whereSeparator: \.isNewline))
    }()

    static func contains(_ token: RepairTaggedToken) -> Bool {
        let roles = switch token.tag {
        case _ where token.hasUnknownRole: ["noun", "verb", "adjective"]
        case .noun: ["noun"]
        case .verb: ["verb"]
        case .adjective: ["adjective"]
        default: [String]()
        }
        // Some words are only about money in the plural, so the word itself counts next to its lemma.
        return [token.lemma?.lowercased(), token.token.normalized].compactMap(\.self).contains { word in
            // A word that can only have one role is listed without it, so a wrong tag does not matter.
            words.contains(word[...]) || roles.contains { words.contains("\(word) \($0)") }
        }
    }
}
