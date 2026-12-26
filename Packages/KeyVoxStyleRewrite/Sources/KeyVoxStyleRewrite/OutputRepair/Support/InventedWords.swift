import Foundation
import KeyVoxLinguistics

/// Finds the words of a rewrite that nothing said nearby accounts for.
struct InventedWords {
    let spoken: [RepairWordToken]
    let written: [RepairWordToken]
    let rewritten: String
    let changes: [SpokenWordAlignment.Change]

    /// How far a said word may be from the written one and still account for it.
    private static let reach = 4
    /// How far a said word may be from another form of it.
    private static let formReach = 8
    /// How far a word may move.
    private static let moveReach = 12
    /// With more words than this in its place, the rewrite did more than swap a word.
    private static let swapLength = 6
    /// The same for a style that may reword.
    private static let rewordedLength = 3

    /// The written words of a change that were not said, neither elsewhere nor joined, split, or shortened. A change
    /// that belongs to a new word order has none, since undoing half of a move breaks the sentence.
    func unsaidWords(in change: SpokenWordAlignment.Change) -> [Int] {
        guard !change.written.isEmpty, change.spoken.count <= Self.swapLength,
              !belongsToNumber(change), !belongsToMove(change) else {
            return []
        }
        let nearbyWords = Set(spoken[said(near: change, within: Self.reach)].map(\.normalized))
        let edges = spoken[said(near: change, within: 1)]
        return change.written.filter { index in
            !nearbyWords.contains(written[index].normalized)
                && !isRun(of: edges, writtenAs: index)
                && !isPiece(index, in: change.written, of: edges)
        }
    }

    /// The unsaid words that go further than rewording, judged by the rewrite alone: nouns, descriptions, names, and
    /// main verbs that stand in for nothing.
    func contentWords(among unsaid: [Int], in change: SpokenWordAlignment.Change, written: [RepairTaggedToken]) -> [Int] {
        unsaid.filter { index in
            if isMangled(written[index]) { return true }
            switch written[index].tag {
            case .noun, .adjective, .otherWord, nil: return !change.spoken.isEmpty && !isInCompound(index)
            case .verb: return completesVerb(index, of: change, in: written)
            default: return false
            }
        }
    }

    /// Whether one of those words is no form of anything said nearby.
    func hasInvention(
        among contentWords: [Int],
        in change: SpokenWordAlignment.Change,
        spoken: [RepairTaggedToken],
        written: [RepairTaggedToken]
    ) -> Bool {
        // Without base forms, every other form of a said word would look invented.
        guard written.contains(where: { $0.lemma != nil }) else { return false }
        // Longer swaps, and words that stand in for a pronoun or an adverb, put the sentence another way.
        let replaced = spoken[change.spoken]
        guard replaced.isEmpty || replaced.count <= Self.rewordedLength && replaced.contains(where: \.namesSomething) else {
            return false
        }
        let roots = Set(spoken[said(near: change, within: Self.formReach)].map(\.root))
        return contentWords.contains { index in
            let word = written[index]
            return !roots.contains(word.root) && !replaced.contains { isForm(word, of: $0) }
        }
    }

    // MARK: Changes to leave alone

    /// Numbers have their own repairs, and a numeral shares no letters with the words it stands for.
    private func belongsToNumber(_ change: SpokenWordAlignment.Change) -> Bool {
        if spoken[change.spoken].contains(where: isNumber) || written[change.written].contains(where: isNumber) { return true }
        if written[change.written].contains(where: { CurrencyUnits.unit(for: $0.text) != nil }) { return true }
        // A word added next to a number is its unit or scale.
        let edges = (change.written.lowerBound - 1..<change.written.upperBound + 1).clamped(to: written.indices)
        return change.spoken.isEmpty && written[edges].contains(where: isNumber)
    }

    private func isNumber(_ token: RepairWordToken) -> Bool {
        token.hasDigit || RepairNumberParsing.canStartSpellOutIntegerParsing(token.normalized)
    }

    /// Whether some of the words left or arrived in another change nearby.
    private func belongsToMove(_ change: SpokenWordAlignment.Change) -> Bool {
        let removed = Set(spoken[change.spoken].map(\.normalized))
        let added = Set(written[change.written].map(\.normalized))
        return changes.contains { other in
            guard other != change else { return false }
            let reach = max(Self.moveReach, change.written.count, other.written.count)
            guard other.written.lowerBound - change.written.upperBound <= reach,
                  change.written.lowerBound - other.written.upperBound <= reach else {
                return false
            }
            return spoken[other.spoken].contains { added.contains($0.normalized) }
                || written[other.written].contains { removed.contains($0.normalized) }
        }
    }

    /// Whether the word is a part of a hyphenated one, whose other parts were said.
    private func isInCompound(_ index: Int) -> Bool {
        let range = written[index].range
        return rewritten[range.upperBound...].first == "-" || rewritten[..<range.lowerBound].last == "-"
    }

    // MARK: Said another way

    /// Whether a run of said words was written as this one word, joined or shortened.
    private func isRun(of said: ArraySlice<RepairWordToken>, writtenAs index: Int) -> Bool {
        said.indices.contains { start in
            said[start...].indices.contains { end in
                let run = said[start...end]
                return run.map(\.normalized).joined() == written[index].normalized
                    || isContraction(written[index], of: run) || isAbbreviation(index, of: run)
            }
        }
    }

    /// Whether the word is a piece of one said word that was written as several, joined or as a contraction.
    private func isPiece(_ index: Int, in range: Range<Int>, of said: ArraySlice<RepairWordToken>) -> Bool {
        let pieces = (range.lowerBound - 1..<range.upperBound + 1).clamped(to: written.indices)
        return pieces.contains { start in
            start <= index && (index..<pieces.upperBound).contains { end in
                let run = written[start...end]
                let joined = run.map(\.normalized).joined()
                return run.count > 1 && said.contains { $0.normalized == joined || isContraction($0, of: run) }
            }
        }
    }

    /// Whether the word is several others pulled together around an apostrophe.
    private func isContraction(_ word: RepairWordToken, of run: ArraySlice<RepairWordToken>) -> Bool {
        guard run.count > 1, let first = run.first?.normalized, let last = run.last?.normalized,
              let apostrophe = word.text.dropFirst().firstIndex(where: { !$0.isLetter && !$0.isNumber }),
              word.normalized.last == last.last else {
            return false
        }
        if word.normalized.hasPrefix(first) { return isSubsequence(word.normalized, of: run.map(\.normalized).joined()) }
        return run.count == 2 && word.normalized.first == first.first && word.text[..<apostrophe].last == last.first
    }

    /// Whether the written word is a short form of the said ones: the same letters in order, starting alike, and
    /// written the way short forms are, without a vowel, in capitals, or with a period that ends no sentence.
    private func isAbbreviation(_ index: Int, of run: ArraySlice<RepairWordToken>) -> Bool {
        let token = written[index]
        let said = run.map(\.normalized).joined()
        guard token.normalized.count < said.count, isSubsequence(token.normalized, of: said),
              isSubsequence(String(run.compactMap(\.normalized.first)), of: token.normalized) else {
            return false
        }
        if token.text.count > 1, token.text.allSatisfy(\.isUppercase) { return true }
        if !token.normalized.contains(where: { "aeiou".contains($0) }) { return true }
        let following = rewritten[token.range.upperBound...]
        guard following.first == "." else { return false }
        return run.count > 1 || token.text.first?.isUppercase == true
            || following.dropFirst().first { !$0.isWhitespace }?.isLowercase == true
    }

    private func isSubsequence(_ letters: String, of word: String) -> Bool {
        guard letters.first == word.first else { return false }
        var remaining = word[...]
        for letter in letters {
            guard let position = remaining.firstIndex(of: letter) else { return false }
            remaining = remaining[remaining.index(after: position)...]
        }
        return true
    }

    // MARK: Another form of a said word

    /// A word the dictionary does not know and nobody said is a misspelled copy of the dictated one.
    private func isMangled(_ word: RepairTaggedToken) -> Bool {
        word.lemma == nil && !word.isFunctionWord && word.token.text.allSatisfy(\.isLetter)
    }

    /// Whether the word was added as the main verb behind a helping verb, like the one that says what somebody can do.
    private func completesVerb(
        _ index: Int,
        of change: SpokenWordAlignment.Change,
        in words: [RepairTaggedToken]
    ) -> Bool {
        change.spoken.isEmpty && index > 0 && index == change.written.lowerBound
            && words[index].lemma != "be"
            && words[index - 1].tag == .verb
            && (index + 1 == words.count || words[index + 1].tag != .verb)
    }

    /// Whether two words name the same currency, share enough letters to be forms of each other, or start alike the
    /// way a spoken reduction does. A name has to be kept exactly, and so does a word the dictionary does not know.
    private func isForm(_ word: RepairTaggedToken, of said: RepairTaggedToken) -> Bool {
        if let unit = CurrencyUnits.unit(for: word), unit.symbol == CurrencyUnits.unit(for: said)?.symbol { return true }
        let isName = word.token.text.first?.isUppercase == true
            && !WordSeparator.startsSentence(after: rewritten[..<word.token.range.lowerBound])
        guard !isName, !isMangled(word) else { return false }

        let letters = Array(word.token.normalized)
        let saidLetters = Array(said.token.normalized)
        guard min(letters.count, saidLetters.count) >= 3 else { return false }
        if letters.starts(with: saidLetters.prefix(3)) { return true }

        var longestShared = 0
        var shared = [Int](repeating: 0, count: letters.count + 1)
        for saidLetter in saidLetters {
            for index in letters.indices.reversed() {
                shared[index + 1] = letters[index] == saidLetter ? shared[index] + 1 : 0
                longestShared = max(longestShared, shared[index + 1])
            }
        }
        return longestShared * 2 >= max(letters.count, saidLetters.count)
    }

    private func said(near change: SpokenWordAlignment.Change, within reach: Int) -> Range<Int> {
        (change.spoken.lowerBound - reach..<change.spoken.upperBound + reach).clamped(to: spoken.indices)
    }
}
