import Foundation

/// Common first names, many of which are ordinary words as well, such as a flower or a month. Written by
/// `Tools/FirstNames/write_first_names.py`. The titles of aristocrats count too, since most people called by one of
/// those have it as their name. Written by `Tools/Models/wordnet-3.0/write_name_titles.py`.
public enum FirstNames {
    private static let names = Set(["first_names", "aristocrat_titles"].flatMap { resource -> [Substring] in
        guard let url = KeyVoxLinguisticsResources.bundle.url(forResource: resource, withExtension: "txt"),
              let contents = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return contents.split(whereSeparator: \.isNewline)
    })

    /// Whether a lowercase word is one of them.
    public static func contains(_ word: String) -> Bool {
        names.contains(word[...])
    }
}
