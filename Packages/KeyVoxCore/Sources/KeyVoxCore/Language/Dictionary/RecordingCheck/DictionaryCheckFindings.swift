/// What checking the recording leaves for the matcher that runs later.
struct DictionaryCheckFindings: Sendable {
    static let none = DictionaryCheckFindings()

    private(set) var refusals = DictionaryRefusals.none
    /// Texts the matcher went through already, which it need not do again.
    private var settled: [(text: String, selection: DictionaryMatcher.Selection)] = []

    init() {}

    init(refusals: DictionaryRefusals) {
        self.refusals = refusals
    }

    init(text: String, selection: DictionaryMatcher.Selection) {
        settled = [(text, selection)]
    }

    mutating func add(_ other: DictionaryCheckFindings) {
        refusals.add(other.refusals)
        settled += other.settled
    }

    /// Nil for a text the matcher has not seen, or that keeps words it did not know about.
    func selection(for text: String) -> DictionaryMatcher.Selection? {
        guard refusals == .none else { return nil }
        // String equality ignores how accents are encoded, which ranges do not.
        return settled.first { $0.text.utf16.elementsEqual(text.utf16) }?.selection
    }
}
