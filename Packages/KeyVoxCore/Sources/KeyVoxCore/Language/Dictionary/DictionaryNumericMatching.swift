import Foundation
import KeyVoxPronunciation

enum DictionaryNumericMatching {
    struct PhraseVariant {
        let normalized: String
        let tokens: [String]
        let numericSourceTokens: [String?]
        let cardinalAliasEligibleTokens: [Bool]
    }

    static func phraseVariants(for normalizedTokens: [String]) -> [PhraseVariant] {
        guard !normalizedTokens.isEmpty else { return [] }

        var variants = [PhraseVariant(
            normalized: "",
            tokens: [],
            numericSourceTokens: [],
            cardinalAliasEligibleTokens: []
        )]
        for token in normalizedTokens {
            let tokenVariants = phraseTokenVariants(for: token)
            variants = variants.flatMap { prefix in
                tokenVariants.map { tokenVariant in
                    let combinedTokens = prefix.tokens + tokenVariant.tokens
                    return PhraseVariant(
                        normalized: combinedTokens.joined(separator: " "),
                        tokens: combinedTokens,
                        numericSourceTokens: prefix.numericSourceTokens + tokenVariant.numericSourceTokens,
                        cardinalAliasEligibleTokens: prefix.cardinalAliasEligibleTokens
                            + tokenVariant.cardinalAliasEligibleTokens
                    )
                }
            }
        }

        return unique(variants.flatMap(variantsWithCardinalAliases))
    }

    /// The spellings to index an entry under. Every number in a long entry multiplies them, so one with many numbers
    /// is only found as written. An ordinal's cardinal spelling needs the checks of scored entries, so a spelling too
    /// long to be scored is left out when the entry has one.
    static func entryVariants(for tokens: [String], maximumScoredTokenCount: Int) -> [PhraseVariant] {
        let isLong = tokens.count > maximumScoredTokenCount
        if isLong, tokens.filter(hasNumber).count > maximumLongEntryNumberCount {
            return [PhraseVariant(
                normalized: tokens.joined(separator: " "),
                tokens: tokens,
                numericSourceTokens: tokens.map { _ in nil },
                cardinalAliasEligibleTokens: tokens.map { _ in false }
            )]
        }

        let hasOrdinal = tokens.contains(where: DictionaryNumericTokens.isOrdinalNumericToken)
        return phraseVariants(for: tokens).filter { variant in
            !variant.tokens.isEmpty
                && (variant.tokens.count <= maximumScoredTokenCount || !hasOrdinal || variant.tokens == tokens)
        }
    }

    private static let maximumLongEntryNumberCount = 4

    private static func hasNumber(_ token: String) -> Bool {
        token.contains(where: \.isNumber) || DictionaryNumericTokens.isNumberToken(token)
    }

    private static func phraseTokenVariants(for normalizedToken: String) -> [PhraseVariant] {
        let numericSourceToken = DictionaryNumericTokens.numericToken(for: normalizedToken)
        var variants = DictionaryNumericTokens.tokenVariants(for: normalizedToken).map { tokenVariant in
            let tokens = tokenVariant.split(separator: " ").map(String.init)
            return PhraseVariant(
                normalized: tokenVariant,
                tokens: tokens,
                numericSourceTokens: tokens.map { _ in numericSourceToken },
                cardinalAliasEligibleTokens: tokens.map { _ in true }
            )
        }

        if let embeddedVariant = embeddedNumericVariant(for: normalizedToken) {
            variants.append(embeddedVariant)
        }
        return variants
    }

    private static func embeddedNumericVariant(for normalizedToken: String) -> PhraseVariant? {
        guard normalizedToken.contains(where: \Character.isNumber),
              normalizedToken.contains(where: \Character.isLetter),
              normalizedToken.allSatisfy({ $0.isNumber || $0.isLetter }) else {
            return nil
        }

        let characters = Array(normalizedToken)
        var runs: [String] = []
        var runStart = 0

        for index in 1..<characters.count where characters[index].isNumber != characters[index - 1].isNumber {
            runs.append(String(characters[runStart..<index]))
            runStart = index
        }
        runs.append(String(characters[runStart...]))

        var tokens: [String] = []
        var numericSourceTokens: [String?] = []
        var cardinalAliasEligibleTokens: [Bool] = []
        for run in runs {
            guard run.first?.isNumber == true else {
                tokens.append(run)
                numericSourceTokens.append(nil)
                cardinalAliasEligibleTokens.append(false)
                continue
            }

            guard let source = DictionaryNumericTokens.numericToken(for: run),
                  let spelling = DictionaryNumericTokens.cardinalSpelling(for: source) else {
                return nil
            }
            let spellingTokens = spelling.split(separator: " ").map(String.init)
            tokens.append(contentsOf: spellingTokens)
            numericSourceTokens.append(contentsOf: spellingTokens.map { _ in source })
            cardinalAliasEligibleTokens.append(contentsOf: spellingTokens.map { _ in false })
        }

        return PhraseVariant(
            normalized: tokens.joined(separator: " "),
            tokens: tokens,
            numericSourceTokens: numericSourceTokens,
            cardinalAliasEligibleTokens: cardinalAliasEligibleTokens
        )
    }

    private static func variantsWithCardinalAliases(_ variant: PhraseVariant) -> [PhraseVariant] {
        let spans = cardinalSpans(for: variant)
        guard !spans.isEmpty else { return [variant] }

        func build(
            spanIndex: Int,
            tokenIndex: Int,
            tokens: [String],
            numericSourceTokens: [String?],
            cardinalAliasEligibleTokens: [Bool]
        ) -> [PhraseVariant] {
            guard tokenIndex < variant.tokens.count else {
                return [PhraseVariant(
                    normalized: tokens.joined(separator: " "),
                    tokens: tokens,
                    numericSourceTokens: numericSourceTokens,
                    cardinalAliasEligibleTokens: cardinalAliasEligibleTokens
                )]
            }

            guard spanIndex < spans.count, spans[spanIndex].start == tokenIndex else {
                return build(
                    spanIndex: spanIndex,
                    tokenIndex: tokenIndex + 1,
                    tokens: tokens + [variant.tokens[tokenIndex]],
                    numericSourceTokens: numericSourceTokens + [variant.numericSourceTokens[tokenIndex]],
                    cardinalAliasEligibleTokens: cardinalAliasEligibleTokens
                        + [variant.cardinalAliasEligibleTokens[tokenIndex]]
                )
            }

            let span = spans[spanIndex]
            let originalTokens = Array(variant.tokens[span.start..<span.end])
            let originalSources = Array(variant.numericSourceTokens[span.start..<span.end])
            let originalAliasEligibility = Array(variant.cardinalAliasEligibleTokens[span.start..<span.end])
            let kept = build(
                spanIndex: spanIndex + 1,
                tokenIndex: span.end,
                tokens: tokens + originalTokens,
                numericSourceTokens: numericSourceTokens + originalSources,
                cardinalAliasEligibleTokens: cardinalAliasEligibleTokens + originalAliasEligibility
            )
            let collapsed = build(
                spanIndex: spanIndex + 1,
                tokenIndex: span.end,
                tokens: tokens + [span.source],
                numericSourceTokens: numericSourceTokens + [span.source],
                cardinalAliasEligibleTokens: cardinalAliasEligibleTokens + [false]
            )
            return kept + collapsed
        }

        return build(
            spanIndex: 0,
            tokenIndex: 0,
            tokens: [],
            numericSourceTokens: [],
            cardinalAliasEligibleTokens: []
        )
    }

    private static func cardinalSpans(
        for variant: PhraseVariant
    ) -> [(start: Int, end: Int, source: String)] {
        var spans: [(start: Int, end: Int, source: String)] = []
        var index = 0

        while index < variant.tokens.count {
            guard variant.numericSourceTokens[index] == nil,
                  variant.cardinalAliasEligibleTokens[index] else {
                index += 1
                continue
            }

            var phrase = ""
            var best: (start: Int, end: Int, source: String)?
            for end in index..<variant.tokens.count {
                guard variant.numericSourceTokens[end] == nil,
                      variant.cardinalAliasEligibleTokens[end] else {
                    break
                }
                phrase = phrase.isEmpty
                    ? variant.tokens[end]
                    : "\(phrase) \(variant.tokens[end])"
                if let source = DictionaryNumericTokens.numericValue(forCardinal: phrase) {
                    best = (start: index, end: end + 1, source: source)
                }
            }

            guard let best else {
                index += 1
                continue
            }

            spans.append(best)
            index = best.end
        }

        return spans
    }

    private static func unique(_ values: [PhraseVariant]) -> [PhraseVariant] {
        var seen = Set<String>()
        return values.filter { seen.insert($0.normalized).inserted }
    }
}
