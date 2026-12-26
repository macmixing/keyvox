import Foundation
import KeyVoxLinguistics

/// Finds the words of a rewrite that nothing said nearby accounts for.
struct InventedWords {
    let spoken: [RepairWordToken]
    let written: [RepairWordToken]
    let rewritten: String

    /// How far a said word may move and still account for the written one.
    private static let reach = 4
    /// How far a said word may be from another form of it.
    private static let formReach = 8
    /// This many unsaid words in one place are a phrase of their own.
    private static let phraseLength = 4

    /// The written words of a change that were not said, said as one word with their neighbours, or shortened.
    func unsaidWords(in change: SpokenWordAlignment.Change) -> [Int] {
        guard !change.written.isEmpty, !hasNumeral(change) else { return [] }
        let nearbyWords = Set(spoken[said(near: change, within: Self.reach)].map(\.normalized))
        let edges = spoken[said(near: change, within: 1)]
        let unsaid = change.written.filter { index in
            let word = written[index].normalized
            return !nearbyWords.contains(word)
                && !isJoined(word, from: edges)
                && !isSplit(index, in: change.written, from: edges)
                && !change.spoken.contains { isAbbreviation(index, of: spoken[$0].normalized) }
        }
        // A number read out in full gains a scale word, which the number repairs settle.
        let onlyAddsToNumber = change.spoken.isEmpty
            && unsaid.allSatisfy { RepairNumberParsing.canStartSpellOutIntegerParsing(written[$0].normalized) }
        return onlyAddsToNumber ? [] : unsaid
    }

    /// The unsaid words that go further than rewording, judged by the rewrite alone: nouns, descriptions, main verbs,
    /// names, and whole phrases.
    func contentWords(among unsaid: [Int], in change: SpokenWordAlignment.Change, written: [RepairTaggedToken]) -> [Int] {
        if unsaid.count >= Self.phraseLength { return unsaid }
        return unsaid.filter { index in
            if isMangled(written[index]) { return true }
            switch written[index].tag {
            case .noun, .adjective, .otherWord, nil: return true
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
        let roots = Set(spoken[said(near: change, within: Self.formReach)].map(\.root))
        let unsaid = contentWords.filter { !roots.contains(written[$0].root) }
        if unsaid.count >= Self.phraseLength { return true }
        let replaced = spoken[change.spoken]
        return self.contentWords(among: unsaid, in: change, written: written).contains { index in
            let word = written[index]
            return isMangled(word) || !replaced.contains { said in
                word.tag == .verb ? isContraction(said, of: word) : isForm(word, of: said)
            }
        }
    }

    // MARK: Said another way

    /// Numbers have their own repairs, and a numeral shares no letters with the words it stands for.
    private func hasNumeral(_ change: SpokenWordAlignment.Change) -> Bool {
        spoken[change.spoken].contains(where: \.hasDigit) || written[change.written].contains(where: \.hasDigit)
    }

    /// Whether the word is several said words written as one.
    private func isJoined(_ word: String, from said: ArraySlice<RepairWordToken>) -> Bool {
        said.indices.contains { start in
            var joined = ""
            for token in said[start...] {
                joined += token.normalized
                guard word.hasPrefix(joined) else { return false }
                if joined.count == word.count { return true }
            }
            return false
        }
    }

    /// Whether the word is a piece of one said word that was written as several.
    private func isSplit(_ index: Int, in range: Range<Int>, from said: ArraySlice<RepairWordToken>) -> Bool {
        let word = written[index].normalized
        let pieces = written[max(range.lowerBound - 1, 0)..<min(range.upperBound + 1, written.count)]
        return said.contains { token in
            token.normalized.count > word.count && token.normalized.contains(word) && isJoined(token.normalized, from: pieces)
        }
    }

    /// Whether the written word is a short form of the said one: the same letters in order, starting alike, and
    /// written the way short forms are, without a vowel, in capitals, or with a period that ends no sentence.
    private func isAbbreviation(_ index: Int, of word: String) -> Bool {
        let token = written[index]
        guard token.normalized.count < word.count, token.normalized.first == word.first else { return false }
        var letters = word[...]
        for letter in token.normalized {
            guard let position = letters.firstIndex(of: letter) else { return false }
            letters = letters[letters.index(after: position)...]
        }
        if !token.normalized.contains(where: { "aeiou".contains($0) }) { return true }
        if token.text.count > 1, token.text.allSatisfy(\.isUppercase) { return true }
        let following = rewritten[token.range.upperBound...]
        guard following.first == "." else { return false }
        return token.text.first?.isUppercase == true
            || following.dropFirst().first { !$0.isWhitespace }?.isLowercase == true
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
        index > 0 && index == change.written.lowerBound
            && words[index].lemma != "be"
            && words[index - 1].tag == .verb
            && (index + 1 == words.count || words[index + 1].tag != .verb)
    }

    /// Spoken contractions keep little more than the start of the verb they stand for.
    private func isContraction(_ said: RepairTaggedToken, of word: RepairTaggedToken) -> Bool {
        (said.tag == .verb || said.tag == .particle)
            && said.token.normalized.prefix(2) == word.token.normalized.prefix(2)
    }

    /// Whether two words name the same currency or share enough letters to be forms of each other. A name has to be
    /// kept exactly.
    private func isForm(_ word: RepairTaggedToken, of said: RepairTaggedToken) -> Bool {
        if let unit = CurrencyUnits.unit(for: word), unit.symbol == CurrencyUnits.unit(for: said)?.symbol { return true }
        let isName = word.token.text.first?.isUppercase == true
            && !WordSeparator.startsSentence(after: rewritten[..<word.token.range.lowerBound])
        guard !isName else { return false }

        let letters = Array(word.token.normalized)
        let saidLetters = Array(said.token.normalized)
        guard min(letters.count, saidLetters.count) >= 3 else { return false }
        if letters.starts(with: saidLetters) { return true }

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
