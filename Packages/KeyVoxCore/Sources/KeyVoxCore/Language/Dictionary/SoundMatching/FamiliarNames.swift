import KeyVoxLinguistics

/// The names so well known that a speech engine writes them right when it hears them.
enum FamiliarNames {
    private static let spellings = try? CapitalizedSpellings()

    static func contains(_ word: String) -> Bool {
        spellings?.spelling(of: word) != nil
    }
}
