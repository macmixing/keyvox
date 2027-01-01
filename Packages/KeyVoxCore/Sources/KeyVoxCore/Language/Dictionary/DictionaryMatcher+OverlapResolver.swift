import Foundation

extension DictionaryMatcher {
    func selectNonOverlapping(
        proposed: [ProposedReplacement],
        rejectedOverlapCounter: inout Int
    ) -> [ProposedReplacement] {
        let alreadyWritten = proposed.filter { $0.difference == .none }
        let spelledOut = proposed.filter { $0.difference != .words }
        let candidates = proposed.filter { candidate in
            candidate.difference != .none
                && !alreadyWritten.contains { $0.keepsItsWords(from: candidate) }
                && !spelledOut.contains { $0.isPart(of: candidate) && $0.replacement == candidate.replacement }
        }
        rejectedOverlapCounter += proposed.count - alreadyWritten.count - candidates.count

        let sorted = candidates.sorted {
            if $0.score == $1.score {
                let lhsLength = $0.tokenEndExclusive - $0.tokenStart
                let rhsLength = $1.tokenEndExclusive - $1.tokenStart
                if lhsLength == rhsLength {
                    return $0.tokenStart < $1.tokenStart
                }
                return lhsLength > rhsLength
            }
            return $0.score > $1.score
        }

        var selected: [ProposedReplacement] = []
        for candidate in sorted {
            let overlaps = selected.contains { existing in
                candidate.tokenStart < existing.tokenEndExclusive && existing.tokenStart < candidate.tokenEndExclusive
            }

            if overlaps {
                rejectedOverlapCounter += 1
                continue
            }

            selected.append(candidate)
        }

        return selected
    }
}

private extension DictionaryMatcher.ProposedReplacement {
    /// Whether `other` has all of these words and more. An entry that is spelled out needs no others.
    func isPart(of other: Self) -> Bool {
        other.tokenStart <= tokenStart && tokenEndExclusive <= other.tokenEndExclusive
            && (other.tokenStart, other.tokenEndExclusive) != (tokenStart, tokenEndExclusive)
    }

    /// Whether these words, which already read like an entry, belong to it however well `other` scores on some of them.
    /// Only an entry that has all of them, or one that reaches beyond them and is spelled out too, can take them.
    func keepsItsWords(from other: Self) -> Bool {
        guard other.tokenStart < tokenEndExclusive, tokenStart < other.tokenEndExclusive, !isPart(of: other) else {
            return false
        }
        let reachesBeyond = other.tokenStart < tokenStart || tokenEndExclusive < other.tokenEndExclusive
        return !reachesBeyond || other.difference != .capitals
    }
}
