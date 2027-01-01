/// Tells when a rewrite says ordinary words where the dictation has a dictionary entry. The dictionary had put the entry
/// over them, or they only had a capital because a sentence started with them.
struct OrdinaryWords {
    let rewritten: String
    /// The words of the rewrite.
    let tokens: [RepairWordToken]

    func stand(at unit: SpokenWordUnit, for word: DictatedDictionaryWord, isMidSentence: Bool) -> Bool {
        let written = tokens[unit.tokens]
        guard word.tokens.count == 1, let first = written.first else { return false }
        if written.count > 1 {
            // A capital at the start of a sentence says nothing about the words.
            return isLowercase(isMidSentence ? first.text : first.text.lowercasingFirstLetter())
                && written.dropFirst().allSatisfy { isLowercase($0.text) }
        }
        return word.startsSentence && !word.isCapitalizedInside && isLowercase(first.text) && !isName(unit, first.text)
    }

    /// Whether the language has the word the rewrite wrote.
    func isKnown(_ unit: SpokenWordUnit) -> Bool {
        !tagged(unit).hasUnknownRole
    }

    /// A noun in the singular that starts a sentence has an article, unless it is a name.
    private func isName(_ unit: SpokenWordUnit, _ text: String) -> Bool {
        tagged(unit).tag == .noun && (unit.endingLength == 0 || text.contains(where: RepairTokenization.isApostrophe))
    }

    private func tagged(_ unit: SpokenWordUnit) -> RepairTaggedToken {
        RepairTokenization.taggedTokens(in: rewritten)[unit.tokens.lowerBound]
    }

    private func isLowercase(_ text: String) -> Bool {
        text.allSatisfy { $0.isLowercase || RepairTokenization.isApostrophe($0) }
    }
}
