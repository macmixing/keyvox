/// What checking the recording leaves for the matcher that runs later.
struct DictionaryCheckFindings: Sendable {
    static let none = DictionaryCheckFindings()

    private(set) var refusals = DictionaryRefusals.none
    /// The texts of the chunks, in the order they were said.
    private var settledTexts: [DictionarySettledText] = []

    init() {}

    init(settled: DictionarySettledText, refusals: DictionaryRefusals = .none) {
        settledTexts = [settled]
        self.refusals = refusals
    }

    mutating func add(_ other: DictionaryCheckFindings) {
        refusals.add(other.refusals)
        settledTexts += other.settledTexts
    }

    /// The changes of a text made of the checked ones, or nil for any other.
    func selection(for text: String) -> DictionaryMatcher.Selection? {
        DictionarySettledText.selection(for: text, madeOf: settledTexts)
    }
}
