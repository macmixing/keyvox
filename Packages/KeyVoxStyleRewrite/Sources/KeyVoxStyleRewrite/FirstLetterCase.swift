extension String {
    var startsWithCapital: Bool {
        first(where: \.isLetter)?.isUppercase == true
    }

    /// True for words whose capital has nothing to do with where a sentence starts.
    var isCapitalizedAnywhere: Bool {
        let letters = filter(\.isLetter)
        return letters.dropFirst().contains(where: \.isUppercase)
            || prefix(while: \.isLetter) == "I"
    }

    func matchingFirstLetterCase(of other: String) -> String {
        other.startsWithCapital ? capitalizingFirstLetter() : lowercasingFirstLetter()
    }

    func capitalizingFirstLetter() -> String {
        changingFirstLetter { $0.uppercased() }
    }

    func lowercasingFirstLetter() -> String {
        changingFirstLetter { $0.lowercased() }
    }

    private func changingFirstLetter(_ change: (Character) -> String) -> String {
        guard let index = firstIndex(where: \.isLetter) else { return self }
        return replacingCharacters(in: index...index, with: change(self[index]))
    }
}
