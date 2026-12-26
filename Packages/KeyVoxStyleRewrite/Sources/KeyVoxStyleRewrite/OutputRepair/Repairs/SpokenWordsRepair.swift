import Foundation
import KeyVoxLinguistics

/// Puts back what the speaker said where the rewrite has words nobody said or lost whole sentences. A change that
/// could be on purpose stays, since bringing back something the speaker took back is worse than missing a word.
struct SpokenWordsRepair {
    private enum Suspect {
        case lost(SpokenWordAlignment.Change)
        case invented(SpokenWordAlignment.Change, unsaid: [Int])
    }

    let wording: RewriteWording

    func repair(original: String, rewritten: String) -> String {
        let spokenWords = RepairTokenization.wordTokens(in: original)
        let written = RepairTokenization.wordTokens(in: rewritten)
        guard !spokenWords.isEmpty, !written.isEmpty else { return rewritten }

        let changes = SpokenWordAlignment.changes(from: spokenWords, to: written)
        let sentences = LostSentences(
            original: original,
            rewritten: rewritten,
            spoken: spokenWords,
            written: written,
            changes: changes,
            wording: wording
        )
        let words = InventedWords(spoken: spokenWords, written: written, rewritten: rewritten, changes: changes)
        lazy var taggedWritten = RepairTokenization.taggedTokens(in: rewritten)
        // Finding the word roles is the slow part, so most rewrites are cleared by their words alone.
        let suspects = changes.indices.compactMap { index -> Suspect? in
            let change = changes[index]
            if let lost = sentences.lostSentences(at: index) {
                return RecognizerLoop.isIn(spokenWords[lost.spoken]) ? nil : .lost(lost)
            }
            var unsaid = words.unsaidWords(in: change)
            if wording == .mayReword, !unsaid.isEmpty {
                unsaid = words.contentWords(among: unsaid, in: change, written: taggedWritten)
            }
            return unsaid.isEmpty ? nil : .invented(change, unsaid: unsaid)
        }
        guard !suspects.isEmpty else { return rewritten }

        let spoken = RepairTokenization.taggedTokens(in: original)
        let edits = suspects.compactMap { suspect -> SpokenTextRestoration.Edit? in
            switch suspect {
            case .lost(let change):
                return sentences.saysSomething(change, spoken: spoken) ? .init(change: change, scope: .sentences) : nil
            case .invented(let change, let unsaid):
                let isInvention = wording == .asSpoken
                    || words.hasInvention(among: unsaid, in: change, spoken: spoken, written: taggedWritten)
                return isInvention ? .init(change: change, scope: .words) : nil
            }
        }
        guard !edits.isEmpty else { return rewritten }
        return SpokenTextRestoration(original: original, spoken: spoken, rewritten: rewritten, written: written)
            .applying(edits)
    }
}
