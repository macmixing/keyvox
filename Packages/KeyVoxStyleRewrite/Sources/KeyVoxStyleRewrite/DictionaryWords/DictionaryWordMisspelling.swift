/// A dictionary entry the model wrote with one letter too many.
/// A word that differs in any other way can be the right one, where the dictionary had put an entry over it.
enum DictionaryWordMisspelling {
    /// In a shorter entry one more letter easily makes another word.
    private static let minimumLength = 6

    /// The unit as the entry with this key and its ending, or nil when it says something else.
    static func reading(_ unit: SpokenWordUnit, as key: String) -> SpokenWordUnit? {
        guard key.count >= minimumLength, unit.tokens.count == 1 else { return nil }
        for ending in [""] + DictatedDictionaryWord.endings where unit.key.hasSuffix(ending) {
            if hasOneMoreLetterInside(unit.key.dropLast(ending.count), than: key) {
                return SpokenWordUnit(key: key, tokens: unit.tokens, endingLength: ending.count)
            }
        }
        return nil
    }

    private static func hasOneMoreLetterInside(_ written: Substring, than key: String) -> Bool {
        guard written.count == key.count + 1, written.first == key.first, written.last == key.last else { return false }
        let start = zip(written, key).prefix { $0 == $1 }.count
        return written.dropFirst(start + 1) == key.dropFirst(start)
    }
}
