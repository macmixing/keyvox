import Foundation

/// The countries, states, provinces, counties, and islands that tell which place a name before them means. Written by
/// `Tools/Models/wordnet-3.0/write_region_names.py`.
public enum RegionNames {
    private static let names: Set<Substring> = {
        guard let url = KeyVoxLinguisticsResources.bundle.url(forResource: "region_names", withExtension: "txt"),
              let contents = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return Set(contents.split(whereSeparator: \.isNewline))
    }()
    private static let longest = names.map(\.count).max() ?? 0

    /// Whether a text starts with one of them, written with its capitals.
    public static func begin(_ text: some StringProtocol) -> Bool {
        let start = String(text.prefix(longest + 1))[...]
        return names.contains(start)
            || start.indices.contains { !start[$0].isLetter && names.contains(start[..<$0]) }
    }
}
