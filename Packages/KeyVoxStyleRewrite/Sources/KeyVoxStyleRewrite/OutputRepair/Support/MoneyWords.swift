import Foundation

/// Words about paying, owning, and worth, which show that a number near them is money. The list is WordNet's words
/// of possession, written by `Tools/Models/wordnet-3.0/write_money_words.py`.
enum MoneyWords {
    private static let words: Set<Substring> = {
        guard let url = Bundle.module.url(forResource: "money_words", withExtension: "txt"),
              let contents = try? String(contentsOf: url, encoding: .utf8) else {
            return []
        }
        return Set(contents.split(whereSeparator: \.isNewline))
    }()

    static func contains(_ token: RepairTaggedToken) -> Bool {
        let role: String
        switch token.tag {
        case .noun: role = "noun"
        case .verb: role = "verb"
        default: return false
        }
        // Some words are only about money in the plural, so the word itself counts next to its lemma.
        return [token.lemma?.lowercased(), token.token.normalized].contains { word in
            word.map { words.contains("\($0) \(role)") } == true
        }
    }
}
