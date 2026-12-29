import Foundation

/// Nouns that name something with a value, such as an attribute or an amount, names of units of measurement, and verbs
/// that give something a value or keep it as it is, as WordNet defines them. Written by `Tools/Models/wordnet-3.0/write_quantity_words.py`.
enum QuantityWords {
    private static let nouns = lines(of: "quantity_nouns")
    private static let units = lines(of: "unit_names")
    private static let settingVerbs = lines(of: "setting_verbs")

    static func isQuantity(_ noun: String) -> Bool {
        nouns.contains(noun[...])
    }

    static func isUnit(_ noun: String) -> Bool {
        units.contains(noun[...])
    }

    static func setsValue(_ verb: String) -> Bool {
        settingVerbs.contains(verb[...])
    }

    private static func lines(of resource: String) -> Set<Substring> {
        guard let url = KeyVoxLinguisticsResources.bundle.url(forResource: resource, withExtension: "txt"),
              let contents = try? String(contentsOf: url, encoding: .utf8) else {
            return []
        }
        return Set(contents.split(whereSeparator: \.isNewline))
    }
}
