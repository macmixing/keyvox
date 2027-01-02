/// What checking the recording leaves for the matcher that runs later.
struct DictionaryCheckFindings: Sendable {
    static let none = DictionaryCheckFindings()

    private(set) var refusals = DictionaryRefusals.none
    /// The texts of the chunks, in the order they were said.
    private var settledTexts: [DictionarySettledText] = []

    init() {}

    init(settled: DictionarySettledText, refusals: DictionaryRefusals) {
        settledTexts = [settled]
        self.refusals = refusals
    }

    /// What is left of a text that could not be checked: its words, which tell where those of the others are.
    init(uncheckedWords: [String]) {
        refusals = DictionaryRefusals(words: uncheckedWords, refused: [])
    }

    mutating func add(_ other: DictionaryCheckFindings) {
        refusals.add(other.refusals)
        settledTexts += other.settledTexts
    }

    /// The changes of a text that was checked in one go, or nil for any other. What is changed in a chunk can
    /// depend on the words of the others, so a text of several is gone through again as a whole.
    func selection(for text: String) -> DictionaryMatcher.Selection? {
        guard settledTexts.count == 1, let settled = settledTexts.first, settled.text == text else { return nil }
        return settled.selection
    }
}
