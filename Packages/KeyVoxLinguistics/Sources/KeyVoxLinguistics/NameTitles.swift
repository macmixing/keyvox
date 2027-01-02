import Foundation

/// Words that stand before a person's name without being a part of it, such as forms of address, relatives, and the
/// days of the week. Written by `Tools/Models/wordnet-3.0/write_name_titles.py`.
public enum NameTitles {
    private static let words: Set<Substring> = {
        guard let url = KeyVoxLinguisticsResources.bundle.url(forResource: "name_titles", withExtension: "txt"),
              let contents = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return Set(contents.split(whereSeparator: \.isNewline))
    }()

    public static func contains(_ word: String) -> Bool {
        words.contains(word[...])
    }
}
