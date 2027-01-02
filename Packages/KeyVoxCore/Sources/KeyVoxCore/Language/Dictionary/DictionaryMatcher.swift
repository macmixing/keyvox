import Foundation
import KeyVoxPronunciation
import KeyVoxLinguistics

public struct DictionaryMatchResult {
    public let text: String
    public let stats: DictionaryMatcher.DebugStats

    public init(text: String, stats: DictionaryMatcher.DebugStats) {
        self.text = text
        self.stats = stats
    }
}

public final class DictionaryMatcher {
    public struct DebugStats: Sendable {
        public var attempted: Int = 0
        public var accepted: Int = 0
        public var rejectedLowScore: Int = 0
        public var rejectedAmbiguity: Int = 0
        public var rejectedCommonWord: Int = 0
        public var rejectedShortToken: Int = 0
        public var rejectedOverlap: Int = 0

        public static let empty = DebugStats()

        public init(
            attempted: Int = 0,
            accepted: Int = 0,
            rejectedLowScore: Int = 0,
            rejectedAmbiguity: Int = 0,
            rejectedCommonWord: Int = 0,
            rejectedShortToken: Int = 0,
            rejectedOverlap: Int = 0
        ) {
            self.attempted = attempted
            self.accepted = accepted
            self.rejectedLowScore = rejectedLowScore
            self.rejectedAmbiguity = rejectedAmbiguity
            self.rejectedCommonWord = rejectedCommonWord
            self.rejectedShortToken = rejectedShortToken
            self.rejectedOverlap = rejectedOverlap
        }

        mutating func add(_ other: DebugStats) {
            attempted += other.attempted
            accepted += other.accepted
            rejectedLowScore += other.rejectedLowScore
            rejectedAmbiguity += other.rejectedAmbiguity
            rejectedCommonWord += other.rejectedCommonWord
            rejectedShortToken += other.rejectedShortToken
            rejectedOverlap += other.rejectedOverlap
        }
    }

    internal let lexicon: PronunciationLexiconProviding
    internal let encoder: PhoneticEncoder
    internal let scorer: ReplacementScorer
    internal let pronouncer: WordPronouncer
    internal let splitJoinMinimumScore = 0.92
    internal let minimumSplitTokenLength = 3
    internal let possessiveStemScoreBoost = 0.06

    /// The longest window scoring compares with entries. Longer entries are only found word for word.
    internal static let maximumScoredTokenCount = 4

    internal private(set) var entryIndexesByTokenCount: [Int: DictionaryEntryIndex] = [:]
    /// Nil without entries that can be matched by sound.
    internal private(set) var soundIndex: DictionarySoundIndex?
    internal private(set) var longEntryIndex = DictionaryLongEntryIndex()
    internal private(set) var emailEntriesByDomain: [String: [DictionaryEmailEntry]] = [:]
    
    public init(
        lexicon: PronunciationLexiconProviding,
        encoder: PhoneticEncoder,
        scorer: ReplacementScorer
    ) {
        self.lexicon = lexicon
        self.encoder = encoder
        self.scorer = scorer
        pronouncer = WordPronouncer(lexicon: lexicon)
    }

    public convenience init() {
        self.init(
            lexicon: PronunciationLexicon.shared,
            encoder: PhoneticEncoder(),
            scorer: .balanced
        )
    }

    // Keep teardown explicit to avoid synthesized deinit runtime issues in test host.
    deinit {}

    public func rebuildIndex(entries: [DictionaryEntry]) {
        var grouped: [Int: [CompiledEntry]] = [:]
        var longEntries = DictionaryLongEntryIndex()
        var emailGrouped: [String: [DictionaryEmailEntry]] = [:]
        var soundEntries: [[CompiledEntry]] = []

        for entry in entries {
            if let emailEntry = DictionaryEmailEntry.fromPhrase(entry.phrase) {
                emailGrouped[emailEntry.domain, default: []].append(emailEntry)
                // Canonical email phrases should participate in email resolution only.
                // Indexing them as generic dictionary phrases can incorrectly rewrite
                // domain tokens (e.g. websites) into email addresses.
                continue
            }

            let compiledForms = compiledEntries(for: entry.phrase)
            guard !compiledForms.isEmpty else { continue }
            soundEntries.append(compiledForms)

            for compiled in compiledForms {
                if compiled.tokens.count <= Self.maximumScoredTokenCount {
                    grouped[compiled.tokens.count, default: []].append(compiled)
                } else {
                    longEntries.insert(
                        compiled,
                        openingSounds: encoder.scoringPhraseSignature(for: Array(compiled.tokens.prefix(2)), lexicon: lexicon)
                    )
                }
            }
        }

        longEntries.sortByLength()
        entryIndexesByTokenCount = grouped.mapValues(DictionaryEntryIndex.init)
        longEntryIndex = longEntries
        soundIndex = soundEntries.isEmpty
            ? nil
            : DictionarySoundIndex(entries: soundEntries, pronouncer: pronouncer, scorer: scorer)
        emailEntriesByDomain = emailGrouped
    }

    /// The entry in each way its words can be split. The text's tokens hold a straight apostrophe and end at a
    /// typographic one, so the first form does the same, and an entry with an apostrophe inside a word has the other
    /// form too.
    private func compiledEntries(for phrase: String) -> [CompiledEntry] {
        let straight = CharacterSet(charactersIn: "'")
        let wholeWords = DictionaryTextNormalization.normalizedPhrase(phrase)
            .split(separator: " ").map { $0.trimmingCharacters(in: straight) }.filter { !$0.isEmpty }
        let parts = wholeWords.flatMap { $0.split(separator: "'").map(String.init) }

        let separated = String(phrase.map { $0 != "'" && DictionaryTextNormalization.isApostrophe($0) ? " " : $0 })
        var tokens = DictionaryTextNormalization.normalizedPhrase(separated).split(separator: " ").map(String.init)
        // The text's tokens never have an apostrophe around a word. Scoring allows for that difference, but a long
        // entry is compared word for word, so its words leave it out too.
        if tokens.count > Self.maximumScoredTokenCount {
            tokens = tokens.map { $0.trimmingCharacters(in: straight) }.filter { !$0.isEmpty }
        }
        guard !tokens.isEmpty else { return [] }

        let isSplit = tokens.count == parts.count
        let form: CompiledEntry.ApostropheForm = isSplit && parts.count != wholeWords.count ? .split : .whole
        var entries = compiledEntries(phrase: phrase, tokens: tokens, apostropheForm: form, isAlternativeForm: false)
        if parts.count != wholeWords.count {
            entries += compiledEntries(
                phrase: phrase,
                tokens: isSplit ? wholeWords : parts,
                apostropheForm: isSplit ? .whole : .split,
                isAlternativeForm: true
            )
        }
        return entries
    }

    private func compiledEntries(
        phrase: String,
        tokens: [String],
        apostropheForm: CompiledEntry.ApostropheForm,
        isAlternativeForm: Bool
    ) -> [CompiledEntry] {
        let normalizedPhrase = tokens.joined(separator: " ")
        let symbols = DictionaryEntrySymbols(phrase: phrase, tokens: tokens)
        var variantsByTokenCount: [Int: [DictionaryNumericMatching.PhraseVariant]] = [:]
        for variant in DictionaryNumericMatching.entryVariants(
            for: tokens,
            maximumScoredTokenCount: Self.maximumScoredTokenCount
        ) {
            variantsByTokenCount[variant.tokens.count, default: []].append(variant)
        }

        return variantsByTokenCount.keys.sorted().flatMap { tokenCount -> [CompiledEntry] in
            guard let variants = variantsByTokenCount[tokenCount], !variants.isEmpty else {
                return []
            }

            func compiled(
                _ variant: DictionaryNumericMatching.PhraseVariant,
                matching phrases: [String]
            ) -> CompiledEntry {
                CompiledEntry(
                    phrase: phrase,
                    normalizedPhrase: variant.normalized,
                    matchingNormalizedPhrases: phrases,
                    tokens: variant.tokens,
                    numericSourceTokens: variant.numericSourceTokens,
                    phoneticPhrase: encoder.scoringPhraseSignature(for: variant.tokens, lexicon: lexicon),
                    stylizedFallbackPhonetic: isStylizedSingleToken(phrase: phrase, tokens: variant.tokens)
                        ? encoder.fallbackSignature(for: variant.normalized)
                        : nil,
                    symbols: symbols,
                    apostropheForm: apostropheForm,
                    isAlternativeForm: isAlternativeForm
                )
            }

            // Long entries are compared word by word, so each of their spellings is an entry of its own.
            guard tokenCount <= Self.maximumScoredTokenCount else {
                return variants.map { compiled($0, matching: [$0.normalized]) }
            }
            let activeVariant = variants.first(where: { $0.normalized == normalizedPhrase }) ?? variants[0]
            return [compiled(activeVariant, matching: variants.map(\.normalized))]
        }
    }

    public func apply(to text: String) -> DictionaryMatchResult {
        apply(to: text, findings: .none)
    }

    func apply(to text: String, findings: DictionaryCheckFindings) -> DictionaryMatchResult {
        let selection = settledReplacements(in: text, findings: findings) ?? selectReplacements(in: text, refusals: findings.refusals)
        var stats = selection.stats
        var output = selection.text
        // Apply from right to left so earlier replacements do not invalidate later NSRanges.
        for item in selection.replacements.sorted(by: { $0.range.location > $1.range.location }) {
            guard let swiftRange = Range(item.range, in: output) else { continue }
            output.replaceSubrange(swiftRange, with: item.replacement)
            stats.accepted += 1
        }

        return DictionaryMatchResult(text: output, stats: stats)
    }

    /// Settles which words to replace, apart from those the recording keeps.
    func selectReplacements(in text: String, refusals: DictionaryRefusals) -> Selection {
        guard !text.isEmpty else { return Selection(text: "") }

        let dictionaryEmailNormalizedInput = normalizeEmailsUsingDictionary(in: text)
        let emailNormalizedInput = EmailAddressNormalizer.normalize(in: dictionaryEmailNormalizedInput)

        guard soundIndex != nil else {
            return Selection(text: emailNormalizedInput)
        }

        let tokens = tokenize(emailNormalizedInput)
        guard !tokens.isEmpty else {
            return Selection(text: emailNormalizedInput)
        }
        let refusedPositions = refusals.positions(in: tokens.map(\.normalized))
        let clauseBoundaryStarts = clauseBoundaryTokenStarts(tokens: tokens)

        var stats = DebugStats()
        var proposed: [ProposedReplacement] = []

        // Pipeline: propose replacements, resolve overlaps deterministically, then apply right-to-left.
        for start in tokens.indices {
            for tokenCount in 1...Self.maximumScoredTokenCount {
                let end = start + tokenCount
                guard end <= tokens.count else { continue }
                guard let entryIndex = entryIndexesByTokenCount[tokenCount] else { continue }

                if let replacement = proposeStandardReplacement(
                    start: start,
                    tokenCount: tokenCount,
                    tokens: tokens,
                    text: emailNormalizedInput,
                    entryIndex: entryIndex,
                    stats: &stats
                ), !crossesSentenceEnd(replacement, tokens: tokens, text: emailNormalizedInput) {
                    proposed.append(replacement)
                }
            }

            if let longEntryReplacement = proposeLongEntryReplacement(
                start: start,
                tokens: tokens,
                text: emailNormalizedInput,
                stats: &stats
            ) {
                proposed.append(longEntryReplacement)
            }

            if let middleInitialReplacement = proposeMiddleInitialThreeTokenReplacement(
                start: start,
                tokens: tokens,
                text: emailNormalizedInput,
                stats: &stats
            ), !crossesSentenceEnd(middleInitialReplacement, tokens: tokens, text: emailNormalizedInput) {
                proposed.append(middleInitialReplacement)
            }

            if let compressedTailReplacement = proposeCompressedTailThreeTokenReplacement(
                start: start,
                tokens: tokens,
                text: emailNormalizedInput,
                stats: &stats
            ), !crossesSentenceEnd(compressedTailReplacement, tokens: tokens, text: emailNormalizedInput) {
                proposed.append(compressedTailReplacement)
            }

            if let exactMultiTokenJoinReplacement = proposeExactMultiTokenJoinReplacement(
                start: start,
                tokens: tokens,
                text: emailNormalizedInput,
                stats: &stats
            ) {
                proposed.append(exactMultiTokenJoinReplacement)
            }

            if let splitReplacement = proposeSplitJoinReplacement(
                start: start,
                tokens: tokens,
                text: emailNormalizedInput,
                stats: &stats
            ) {
                proposed.append(splitReplacement)
            }

            if let mergedTokenReplacement = proposeMergedTokenReplacement(
                start: start,
                tokens: tokens,
                text: emailNormalizedInput,
                stats: &stats
            ) {
                proposed.append(mergedTokenReplacement)
            }
        }

        var selected = selectNonOverlapping(
            proposed: removingRefused(refusedPositions, from: proposed, tokens: tokens),
            rejectedOverlapCounter: &stats.rejectedOverlap
        )
        if selected.contains(where: \.requiresPeerSupport) {
            let independent = selected.filter { !$0.requiresPeerSupport }
            if independent.isEmpty {
                let rejectedCount = selected.filter(\.requiresPeerSupport).count
                stats.rejectedCommonWord += rejectedCount
                selected.removeAll(where: \.requiresPeerSupport)
            } else {
                let beforeCount = selected.count
                selected.removeAll { candidate in
                    guard candidate.requiresPeerSupport else { return false }
                    return !hasClauseLocalIndependentSupport(
                        for: candidate,
                        independent: independent,
                        clauseBoundaryStarts: clauseBoundaryStarts
                    )
                }
                stats.rejectedCommonWord += (beforeCount - selected.count)
            }
        }
        let sounds = soundMatchText(of: tokens, in: emailNormalizedInput)
        if let sounds {
            selected += selectNonOverlapping(
                proposed: removingRefused(
                    refusedPositions,
                    from: proposeSoundReplacements(
                        sounds,
                        tokens: tokens,
                        text: emailNormalizedInput,
                        selected: selected
                    ),
                    tokens: tokens
                ),
                rejectedOverlapCounter: &stats.rejectedOverlap
            )
        }
        return Selection(
            text: emailNormalizedInput,
            tokens: tokens,
            sounds: sounds,
            replacements: selected,
            stats: stats
        )
    }

    private func hasClauseLocalIndependentSupport(
        for candidate: ProposedReplacement,
        independent: [ProposedReplacement],
        clauseBoundaryStarts: [Int]
    ) -> Bool {
        let clauseIndex = clauseIndexForTokenStart(candidate.tokenStart, clauseBoundaryStarts: clauseBoundaryStarts)
        let minimumSupportTokenCount = 2
        return independent.contains { support in
            clauseIndexForTokenStart(support.tokenStart, clauseBoundaryStarts: clauseBoundaryStarts) == clauseIndex
                && (support.tokenEndExclusive - support.tokenStart) >= minimumSupportTokenCount
        }
    }

    private func clauseBoundaryTokenStarts(tokens: [Token]) -> [Int] {
        guard !tokens.isEmpty else { return [] }

        var boundaries: [Int] = []
        boundaries.reserveCapacity(tokens.count / 4)

        for (index, token) in tokens.enumerated() {
            guard token.lexicalClass == .conjunction else { continue }
            let boundaryStart = index + 1
            if boundaryStart < tokens.count {
                boundaries.append(boundaryStart)
            }
        }

        return boundaries
    }

    private func clauseIndexForTokenStart(_ tokenStart: Int, clauseBoundaryStarts: [Int]) -> Int {
        guard tokenStart > 0 else { return 0 }
        var index = 0
        for boundaryStart in clauseBoundaryStarts {
            if boundaryStart >= tokenStart { break }
            index += 1
        }
        return index
    }
}
