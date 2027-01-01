/// What the cleanup runs of one dictation have in common: its dictionary, its language, and the
/// stage outputs a later run can take over from an earlier one.
///
/// A dictation creates its own context and drops it when it is done, so nothing carries over to
/// another dictation. `TranscriptionPostProcessor` reads and writes it only on its serial queue.
final class TranscriptionCleanupContext: @unchecked Sendable {
    enum Stage: Hashable {
        case beforeLists
        case lists(ListRenderMode)
        case afterLists
        case finishing
    }

    let dictionaryEntries: [DictionaryEntry]
    let languageCode: String?
    /// What the recording said about the dictionary entries.
    let dictionaryFindings: DictionaryCheckFindings
    private var outputs: [Stage: [(input: String, output: String)]] = [:]

    init(
        dictionaryEntries: [DictionaryEntry],
        languageCode: String?,
        dictionaryFindings: DictionaryCheckFindings = .none
    ) {
        self.dictionaryEntries = dictionaryEntries
        self.languageCode = languageCode
        self.dictionaryFindings = dictionaryFindings
    }

    /// Returns what `stage` already made from exactly this input, or runs it.
    func output(of stage: Stage, for input: String, run: (String) -> String) -> String {
        // String equality ignores how accents are encoded, which the stages do not.
        if let earlier = outputs[stage]?.first(where: { $0.input.utf16.elementsEqual(input.utf16) }) {
            return earlier.output
        }

        let output = run(input)
        outputs[stage, default: []].append((input, output))
        return output
    }
}
