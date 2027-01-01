import Foundation

extension DictionaryMatcher {
    func proposeExactMultiTokenJoinReplacement(
        start: Int,
        tokens: [Token],
        text: String,
        stats: inout DebugStats
    ) -> ProposedReplacement? {
        for tokenCount in stride(from: 4, through: 3, by: -1) {
            let end = start + tokenCount
            guard end <= tokens.count else { continue }

            let window = Array(tokens[start..<end])
            guard !isLikelyDomainTokenSplit(window: window, text: text) else { continue }

            stats.attempted += 1
            guard let candidate = exactSplitJoinCandidate(for: start..<end, tokens: tokens, text: text) else {
                continue
            }

            return proposedReplacement(
                entry: candidate,
                suffix: "",
                window: start..<end,
                tokens: tokens,
                text: text,
                score: 1.0
            )
        }

        return nil
    }

    /// Finds an entry with fewer tokens than the window whose every token is spelled
    /// exactly by consecutive window tokens, so only split words are rejoined.
    private func exactSplitJoinCandidate(for range: Range<Int>, tokens: [Token], text: String) -> CompiledEntry? {
        let window = Array(tokens[range])
        for entryTokenCount in 1..<window.count {
            guard let entryIndex = entryIndexesByTokenCount[entryTokenCount] else { continue }
            let firstTokens = (1...(window.count - entryTokenCount + 1)).map { spokenCount in
                window.prefix(spokenCount).map(\.normalized).joined()
            }
            let candidates = entryIndex.entries(withAnyFirstToken: firstTokens)
            if let candidate = candidates.first(where: {
                isExactSplit(of: $0.tokens, in: window)
                    && hasWrittenSymbolEvidence(for: $0, window: range, tokens: tokens, text: text)
            }) {
                return candidate
            }
        }
        return nil
    }

    private func isExactSplit(of entryTokens: [String], in window: [Token]) -> Bool {
        var windowIndex = 0
        for entryToken in entryTokens {
            var joined = ""
            while windowIndex < window.count, joined.count < entryToken.count {
                joined += window[windowIndex].normalized
                windowIndex += 1
            }
            guard joined == entryToken else { return false }
        }
        return windowIndex == window.count
    }
}
