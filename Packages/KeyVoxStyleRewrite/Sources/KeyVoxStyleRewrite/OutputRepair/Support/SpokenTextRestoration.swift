import Foundation

/// Puts dictated words back into a rewrite so the result still reads as one text, with the right spacing, sentence
/// starts, punctuation, and line breaks.
struct SpokenTextRestoration {
    enum Scope {
        /// The rewrite swapped or added a few words, so its punctuation around them still fits.
        case words
        /// Whole sentences are missing, so the punctuation around them is missing too.
        case sentences
    }

    struct Edit {
        let change: SpokenWordAlignment.Change
        let scope: Scope
    }

    /// The dictated words of a change, ready to be written.
    private struct Phrase {
        let text: String
        let first: RepairTaggedToken
        let left: String
        let right: String
    }

    let original: String
    let spoken: [RepairTaggedToken]
    let rewritten: String
    let written: [RepairWordToken]

    /// Applies edits that are in reading order.
    func applying(_ edits: [Edit]) -> String {
        var result = ""
        var cursor = rewritten.startIndex
        for edit in edits {
            let range = edit.change.written
            result += rewritten[cursor..<writtenEnd(before: range.lowerBound)]
            result += replacement(for: edit, after: result)
            cursor = writtenStart(at: range.upperBound)

            guard range.upperBound < written.count else { continue }
            let next = written[range.upperBound]
            result += cased(next, saidAt: edit.change.spoken.upperBound, after: result)
            cursor = next.range.upperBound
        }
        return result + rewritten[cursor...]
    }

    // MARK: Replacing

    private func replacement(for edit: Edit, after result: String) -> String {
        let range = edit.change.written
        let left = writtenSeparator(before: range.lowerBound)
        let right = writtenSeparator(before: range.upperBound)
        let whole = range.isEmpty ? left : WordSeparator.strongest([left, right])
        guard let phrase = phrase(edit.change.spoken) else { return whole }

        let separators: (left: String, right: String)
        if edit.scope == .sentences || range.isEmpty {
            separators = WordSeparator.around(
                phrase: (phrase.left, phrase.right),
                rewrite: whole,
                opensText: range.lowerBound == 0,
                endsText: range.upperBound == written.count
            )
        } else {
            separators = (
                joinsWords(left, unlike: phrase.left) ? phrase.left : left,
                range.upperBound < written.count && belongsToRewrite(right, unlike: phrase.right) ? phrase.right : right
            )
        }
        return separators.left + cased(phrase, for: edit.change, after: result + separators.left) + separators.right
    }

    /// Whether the rewrite made one word, as with a hyphen, out of words that were dictated apart.
    private func joinsWords(_ separator: String, unlike dictated: String) -> Bool {
        !separator.isEmpty && !separator.contains(where: \.isWhitespace) && dictated.contains(where: \.isWhitespace)
    }

    /// Whether the mark only made sense after the word of the rewrite: a sentence end or a hyphen nobody dictated.
    private func belongsToRewrite(_ separator: String, unlike dictated: String) -> Bool {
        joinsWords(separator, unlike: dictated)
            || WordSeparator.endsSentence(separator) && !WordSeparator.endsSentence(dictated)
    }

    // MARK: The dictated words

    /// The dictated words without hesitation sounds and stuttered small words.
    private func phrase(_ range: Range<Int>) -> Phrase? {
        let kept = range.filter { !spoken[$0].isHesitation && !isStuttered($0) }
        guard let first = kept.first, let last = kept.last else { return nil }

        var text = spoken[first].token.text
        for (previous, index) in zip(kept, kept.dropFirst()) {
            let separator = dictatedSeparator(from: previous, to: index)
            let word = spoken[index].token.text
            text += separator
            text += index > previous + 1 && WordSeparator.endsSentence(separator) ? word.capitalizingFirstLetter() : word
        }
        return Phrase(
            text: text,
            first: spoken[first],
            left: dictatedSeparator(from: range.lowerBound - 1, to: first),
            right: dictatedSeparator(from: last, to: range.upperBound)
        )
    }

    /// Whether a small word is said again right away, which only happens when somebody stumbles.
    private func isStuttered(_ index: Int) -> Bool {
        let word = spoken[index]
        guard word.isFunctionWord,
              let next = spoken[(index + 1)...].firstIndex(where: { !$0.isHesitation }),
              spoken[next].token.normalized == word.token.normalized else {
            return false
        }
        return next > index + 1 || dictatedSeparator(from: index, to: next).allSatisfy(\.isWhitespace)
    }

    /// The separator between two dictated words when the words between them are left out.
    private func dictatedSeparator(from left: Int, to right: Int) -> String {
        WordSeparator.strongest((left..<right).map { index in
            let start = index < 0 ? original.startIndex : spoken[index].token.range.upperBound
            let end = index + 1 < spoken.count ? spoken[index + 1].token.range.lowerBound : original.endIndex
            return String(original[start..<end])
        })
    }

    // MARK: Casing

    private func cased(_ phrase: Phrase, for change: SpokenWordAlignment.Change, after result: String) -> String {
        if WordSeparator.startsSentence(after: result[...]) {
            return WordSeparator.opensListLine(phrase.left) ? phrase.text : phrase.text.capitalizingFirstLetter()
        }
        // One word swapped for another keeps the capital the rewrite gave it inside a sentence, as for a name.
        if change.spoken.count == 1, change.written.count == 1 {
            let replaced = written[change.written.lowerBound]
            if replaced.text.first?.isUppercase == true, !replaced.isFirstPerson,
               !WordSeparator.startsSentence(after: rewritten[..<replaced.range.lowerBound]) {
                return phrase.text.capitalizingFirstLetter()
            }
        }
        let openedSentence = WordSeparator.startsSentence(after: original[..<phrase.first.token.range.lowerBound])
        return openedSentence && phrase.first.losesCapitalInsideSentence ? phrase.text.lowercasingFirstLetter() : phrase.text
    }

    /// The word after an edit, which may have gained or lost its place at the start of a sentence.
    private func cased(_ token: RepairWordToken, saidAt spokenIndex: Int, after result: String) -> String {
        let startsSentence = WordSeparator.startsSentence(after: result[...])
        guard startsSentence != WordSeparator.startsSentence(after: rewritten[..<token.range.lowerBound]) else {
            return token.text
        }
        if startsSentence { return token.text.capitalizingFirstLetter() }
        guard spoken.indices.contains(spokenIndex) else { return token.text }
        let said = spoken[spokenIndex]
        let isLowercase = said.token.text.first?.isLowercase == true || said.losesCapitalInsideSentence
        return isLowercase ? token.text.lowercasingFirstLetter() : token.text
    }

    // MARK: Positions

    private func writtenEnd(before index: Int) -> String.Index {
        index > 0 ? written[index - 1].range.upperBound : rewritten.startIndex
    }

    private func writtenStart(at index: Int) -> String.Index {
        index < written.count ? written[index].range.lowerBound : rewritten.endIndex
    }

    private func writtenSeparator(before index: Int) -> String {
        String(rewritten[writtenEnd(before: index)..<writtenStart(at: index)])
    }
}

private extension String {
    func capitalizingFirstLetter() -> String {
        prefix(1).uppercased() + dropFirst()
    }

    func lowercasingFirstLetter() -> String {
        prefix(1).lowercased() + dropFirst()
    }
}
