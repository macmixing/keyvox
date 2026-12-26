import Foundation

/// Speech recognition can write a number as a word that sounds the same, or the other way around. Where the model
/// put that right, this puts its word into the dictated text, so the number repairs see what was really said.
struct SoundalikeNumberAgreement {
    private typealias Edit = (index: Int, word: String)

    func settled(original: String, rewritten: String) -> String {
        let tokens = RepairTokenization.wordTokens(in: original)
        let rewrittenTokens = RepairTokenization.wordTokens(in: rewritten)
        guard tradesNumber(tokens, rewrittenTokens) else { return original }

        var edits: [NumberEvidenceRepairSupport.Edit] = []
        for gap in gaps(between: tokens, and: rewrittenTokens) {
            let dictated = Array(tokens[gap.dictated])
            let written = Array(rewrittenTokens[gap.written])
            for edit in heardAsWords(dictated, written: written, in: rewritten) + heardAsNumbers(dictated, written: written) {
                edits.append((dictated[edit.index].range, edit.word))
            }
        }
        return NumberEvidenceRepairSupport.applying(edits, to: original)
    }

    /// Whether a number is only on one side. Most rewrites end here, before any words are lined up.
    private func tradesNumber(_ dictated: [RepairWordToken], _ written: [RepairWordToken]) -> Bool {
        var counts: [String: (count: Int, token: RepairWordToken)] = [:]
        for token in dictated { counts[token.normalized, default: (0, token)].count += 1 }
        for token in written { counts[token.normalized, default: (0, token)].count -= 1 }
        return counts.values.contains { $0.count != 0 && RepairNumberParsing.mayBeNumber($0.token) }
    }

    /// The words that differ between two words both texts share, or between one of those and an end of the text.
    private func gaps(
        between dictated: [RepairWordToken],
        and written: [RepairWordToken]
    ) -> [(dictated: Range<Int>, written: Range<Int>)] {
        let matches = RepairMatching.matchOriginalTokens(dictated, to: written).sorted { $0.key < $1.key }
        let starts = [(0, 0)] + matches.map { ($0.key + 1, $0.value + 1) }
        let ends = matches.map { ($0.key, $0.value) } + [(dictated.count, written.count)]
        return zip(starts, ends).compactMap { start, end in
            guard start.0 < end.0, start.1 < end.1 else { return nil }
            return (start.0..<end.0, start.1..<end.1)
        }
    }

    // MARK: Numbers heard as words

    /// Empty unless the dictated words explain every number written in their place, so an invented number next to a
    /// corrected one is still undone.
    private func heardAsWords(_ dictated: [RepairWordToken], written: [RepairWordToken], in text: String) -> [Edit] {
        var edits: [Edit] = []
        var explainedCount = 0
        for run in numberRuns(in: written, text: text) {
            let number = Array(written[run])
            // A number that was dictated as one needs no pronunciations.
            let hearings: [(RepairWordToken) -> String?] = [Self.spokenNumberPart, {
                Self.spokenNumberPart($0) ?? NumberSoundalikes.numberWord(soundingLike: $0)
            }]
            guard let explanation = hearings.lazy.compactMap({ hear in
                self.places(of: run, writtenCount: written.count, in: dictated, hear: hear)
                    .first { $0[0].index >= explainedCount && self.saysNumber($0.map(\.word), written: number, in: text) }
            }).first else {
                return []
            }
            explainedCount = explanation[explanation.count - 1].index + 1
            edits += explanation.filter { Self.spokenNumberPart(dictated[$0.index]) == nil }
        }
        return edits
    }

    private static func spokenNumberPart(_ token: RepairWordToken) -> String? {
        RepairNumberParsing.mayBeNumber(token) || token.normalized == "and" ? token.normalized : nil
    }

    /// Dictated words that can be the written number, with as many words before them, or after them, as it has.
    private func places(
        of run: Range<Int>,
        writtenCount: Int,
        in dictated: [RepairWordToken],
        hear: (RepairWordToken) -> String?
    ) -> [[Edit]] {
        func heard(_ indices: some Sequence<Int>) -> [Edit] {
            var words: [Edit] = []
            for index in indices {
                guard let word = hear(dictated[index]) else { break }
                words.append((index, word))
            }
            return words
        }
        let end = dictated.count - (writtenCount - run.upperBound)
        let fromStart = heard(dictated.indices.dropFirst(run.lowerBound))
        let toEnd = Array(heard((0..<max(0, end)).reversed()).reversed())
        return fromStart.indices.reversed().map { Array(fromStart[...$0]) } + toEnd.indices.map { Array(toEnd[$0...]) }
    }

    /// Words that belong to one number, including the parts of a figure such as a clock time.
    private func numberRuns(in tokens: [RepairWordToken], text: String) -> [Range<Int>] {
        var runs: [Range<Int>] = []
        for index in tokens.indices where RepairNumberParsing.mayBeNumber(tokens[index]) {
            if let last = runs.last, last.upperBound == index, isOneNumber(tokens[index - 1], tokens[index], in: text) {
                runs[runs.count - 1] = last.lowerBound..<index + 1
            } else {
                runs.append(index..<index + 1)
            }
        }
        return runs
    }

    private func isOneNumber(_ left: RepairWordToken, _ right: RepairWordToken, in text: String) -> Bool {
        let separator = text[left.range.upperBound..<right.range.lowerBound]
        return RepairNumberParsing.isNumberRunSeparator(between: left, and: right, in: text)
            || [",", ":", "."].contains(separator)
    }

    private func saysNumber(_ heard: [String], written: [RepairWordToken], in text: String) -> Bool {
        if heard == written.map(\.normalized) { return true }
        let range = written[0].range.lowerBound..<written[written.count - 1].range.upperBound
        let writtenText = String(text[range])
        let tokens = heard.map { RepairWordToken(text: $0, normalized: $0, range: range) }
        if WrittenNumberForm.text(for: tokens, like: writtenText) == writtenText { return true }
        guard let value = SpokenWholeNumber.value(of: heard) else { return false }
        return value == Int(writtenText.replacingOccurrences(of: ",", with: ""))
            || value == SpokenWholeNumber.value(of: written.map(\.text))
    }

    // MARK: Words heard as numbers

    private func heardAsNumbers(_ dictated: [RepairWordToken], written: [RepairWordToken]) -> [Edit] {
        dictated.indices.compactMap { index in
            guard RepairNumberParsing.mayBeNumber(dictated[index]),
                  let value = RepairNumberParsing.numericValue(for: dictated[index]),
                  let numberWord = RepairNumberParsing.spellOutString(for: value) else {
                return nil
            }
            let places = [index, written.count - (dictated.count - index)].filter(written.indices.contains)
            return places.lazy.map { written[$0] }.first {
                !RepairNumberParsing.mayBeNumber($0) && NumberSoundalikes.numberWord(soundingLike: $0) == numberWord
            }.map { (index, $0.text) }
        }
    }
}
