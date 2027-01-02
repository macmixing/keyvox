/// The compiled entries with more tokens than scoring compares, found by the sounds of their first two tokens.
struct DictionaryLongEntryIndex {
    typealias Entry = DictionaryMatcher.CompiledEntry

    private var entriesByOpeningSounds: [String: [Entry]] = [:]

    private(set) var maximumTokenCount = 0

    var isEmpty: Bool { entriesByOpeningSounds.isEmpty }

    mutating func insert(_ entry: Entry, openingSounds: String) {
        entriesByOpeningSounds[openingSounds, default: []].append(entry)
        maximumTokenCount = max(maximumTokenCount, entry.tokens.count)
    }

    /// Longest first, and in dictionary order among entries of the same length.
    mutating func sortByLength() {
        for (openingSounds, entries) in entriesByOpeningSounds where entries.count > 1 {
            entriesByOpeningSounds[openingSounds] = entries.enumerated()
                .sorted { lhs, rhs in
                    lhs.element.tokens.count == rhs.element.tokens.count
                        ? lhs.offset < rhs.offset
                        : lhs.element.tokens.count > rhs.element.tokens.count
                }
                .map(\.element)
        }
    }

    func entries(withOpeningSounds openingSounds: String) -> [Entry] {
        entriesByOpeningSounds[openingSounds] ?? []
    }
}
