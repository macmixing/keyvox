import Foundation

/// Which capitals inside a sentence the casing head judges.
extension WordSpanTokenizer {
    /// Common words inside a sentence or after a comma that carry a capital first letter and no other, and are
    /// not part of a title, proper-noun run, hyphenated compound, or numbered label. Only the most frequent
    /// words may follow a capitalized one.
    func midSentenceCapitals(using tokenizer: SentencePieceTokenizer) -> [Int] {
        var candidates: [Int] = []
        for index in words.indices.dropFirst() {
            let range = words[index].range
            guard unlocked(range) else { continue }
            let prevGap = gap(before: index)
            let afterComma = prevGap.trimmingCharacters(in: .whitespacesAndNewlines) == ","
            guard afterComma || (!prevGap.isEmpty && prevGap.allSatisfy(\.isWhitespace)) else { continue }
            let word = wordText(index)
            guard word.allSatisfy({ $0.isLetter || Self.apostrophes.contains($0) }),
                  isCapitalized(word),
                  baseLength(word) > 1
            else { continue }

            let nextGap = gap(after: index)
            if nextGap.hasPrefix("-") { continue }
            if !nextGap.isEmpty,
               nextGap.allSatisfy(\.isWhitespace),
               index + 1 < words.count,
               wordText(index + 1).unicodeScalars.first.map(CharacterSet.decimalDigits.contains) == true {
                continue
            }

            let prevWord = wordText(index - 1)
            if !afterComma, !isLower(prevWord), !isFrequent(word, tokenizer: tokenizer) {
                let allowedStart = isSentenceStart(index - 1)
                    && isCapitalized(prevWord)
                    && isFrequent(prevWord, tokenizer: tokenizer)
                if !allowedStart { continue }
            }

            if index + 1 < words.count,
               !hasClauseBreak(nextGap),
               wordText(index + 1).first?.isUppercase == true {
                continue
            }

            if isBridgedToTitle(index) { continue }
            guard isCommon(word, tokenizer: tokenizer) else { continue }
            candidates.append(index)
        }
        return candidates
    }

    private func baseLength(_ word: String) -> Int {
        word.prefix { !Self.apostrophes.contains($0) }.count
    }

    private func isLower(_ word: String) -> Bool {
        word.contains(where: \.isLowercase) && !word.contains(where: \.isUppercase)
    }

    private func isTitleWord(_ index: Int) -> Bool {
        guard words.indices.contains(index) else { return false }
        let word = wordText(index)
        return baseLength(word) > 1 && isCapitalized(word)
    }

    private func isSentenceStart(_ index: Int) -> Bool {
        if index == 0 { return true }
        let trimmed = gap(before: index).trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.last.map(Self.terminals.contains) == true
    }

    private func hasClauseBreak(_ string: String) -> Bool {
        string.contains(where: Self.clauseBreaks.contains)
    }

    private func isBridgedToTitle(_ index: Int) -> Bool {
        for back in 2...3 {
            let j = index - back
            guard j > 0 else { continue }
            let noBreak = ((j + 1)...index).allSatisfy { !hasClauseBreak(gap(before: $0)) }
            let shortLower = ((j + 1)..<index).allSatisfy {
                let between = wordText($0)
                return isLower(between) && between.count <= 4
            }
            if noBreak && shortLower && !isSentenceStart(j) && isTitleWord(j) {
                return true
            }
        }
        for fwd in 2...3 {
            let j = index + fwd
            guard j < words.count else { continue }
            let noBreak = ((index + 1)...j).allSatisfy { !hasClauseBreak(gap(before: $0)) }
            let shortLower = ((index + 1)..<j).allSatisfy {
                let between = wordText($0)
                return isLower(between) && between.count <= 4
            }
            if noBreak && shortLower && isTitleWord(j) {
                return true
            }
        }
        return false
    }

    private func spDiff(_ word: String, tokenizer: SentencePieceTokenizer) -> Float {
        let lowerScore = tokenizer.encode(word.lowercased(), words: []).ids.reduce(Float(0)) {
            $0 + tokenizer.score(of: $1)
        }
        let upperScore = tokenizer.encode(word, words: []).ids.reduce(Float(0)) {
            $0 + tokenizer.score(of: $1)
        }
        return lowerScore - upperScore
    }

    private func isFrequent(_ word: String, tokenizer: SentencePieceTokenizer) -> Bool {
        let lower = tokenizer.encode(word.lowercased(), words: []).ids
        return lower.count == 1 && lower[0] < Self.commonPieceLimit
    }

    private func isCommon(_ word: String, tokenizer: SentencePieceTokenizer) -> Bool {
        let lower = tokenizer.encode(word.lowercased(), words: []).ids
        guard lower.count == 1 else { return false }
        return lower[0] < Self.commonPieceLimit || spDiff(word, tokenizer: tokenizer) >= Self.spDiffLimit
    }

    private static let apostrophes: Set<Character> = ["'", "’"]
    private static let terminals: Set<Character> = [".", "?", "!"]
    private static let clauseBreaks: Set<Character> = [
        ".", "?", "!", "…", ",", ";", ":", "(", ")", "[", "]", "\"", "“", "”"
    ]
    private static let commonPieceLimit = 500
    private static let spDiffLimit: Float = 4.0
}
