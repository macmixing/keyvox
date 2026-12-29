import Foundation
import KeyVoxPronunciation
import XCTest
@testable import KeyVoxCore

/// Every lookup that replaces a pass over the whole dictionary has to find what that pass would have found.
@MainActor
final class DictionaryCandidateShortlistTests: LinguisticAnalyzerTestCase {
    private struct Selection: Equatable {
        let phrase: String
        let score: Double
        let secondBestScore: Double
        let suffix: String
        let observed: String
        let usesTrailingForm: Bool

        init?(_ selection: DictionaryMatcher.StandardCandidateSelection?) {
            guard let selection else { return nil }
            phrase = selection.candidate.entry.phrase
            score = selection.candidate.score.final
            secondBestScore = selection.secondBestScore
            suffix = selection.candidate.replacementSuffix
            observed = selection.observedNormalized
            usesTrailingForm = selection.usesCandidateRelativeTrailingForm
        }
    }

    func testShortlistSelectsTheSameEntryAsScoringEveryEntry() async {
        for minimumPhoneticSimilarity in [ReplacementScorer.balanced.minimumPhoneticSimilarity, 0.3, 0.9] {
            var words = GeneratedWords(seed: 11)
            var selected = 0
            var leftOut = 0

            for _ in 0..<6 {
                let matcher = makeMatcher(words: &words, minimumPhoneticSimilarity: minimumPhoneticSimilarity)
                let text = words.text(from: matcher.allEntries, wordCount: 25)
                let tokens = matcher.tokenize(text)

                forEachWindow(in: tokens) { start, tokenCount, window in
                    guard let entryIndex = matcher.entryIndexesByTokenCount[tokenCount] else { return }
                    let observedNormalized = window.map(\.normalized).joined(separator: " ")
                    let observedForms = matcher.observedFormsForWindow(
                        tokenCount: tokenCount,
                        window: window,
                        observedNormalized: observedNormalized,
                        observedPhonetic: window.map(\.phonetic).joined(separator: " ")
                    )
                    let shortlist = matcher.standardCandidates(in: entryIndex, observedForms: observedForms)
                    func selection(from candidates: [DictionaryMatcher.CompiledEntry]) -> Selection? {
                        Selection(matcher.selectBestStandardCandidate(
                            start: start,
                            tokenCount: tokenCount,
                            tokens: tokens,
                            text: text,
                            candidates: candidates,
                            window: window,
                            observedNormalized: observedNormalized,
                            observedForms: observedForms
                        ))
                    }

                    let expected = selection(from: entryIndex.entries)
                    XCTAssertEqual(selection(from: shortlist), expected, "\(observedNormalized) in \(text)")
                    selected += expected == nil ? 0 : 1
                    leftOut += entryIndex.entries.count - shortlist.count
                }
            }

            XCTAssertGreaterThan(selected, 0)
            XCTAssertGreaterThan(leftOut, 0)
        }
    }

    func testShortlistKeepsAnExactlySpelledEntryThatSoundsDifferent() async throws {
        // The digits and the compact spelling name one number, but only the compact spelling has a pronunciation.
        try assertShortlistKeepsEntry(
            "fiftyone",
            pronouncedAs: "M",
            spokenToken: 0,
            in: "51",
            becauseOf: { entry, spoken, _ in entry.matchingNormalizedPhrases.contains(spoken.normalized) }
        )
    }

    func testShortlistKeepsAStylizedEntryThatOnlyMatchesByFallbackSound() async throws {
        try assertShortlistKeepsEntry(
            "KeyVox",
            pronouncedAs: "M",
            spokenToken: 1,
            in: "use Kevox",
            becauseOf: { entry, spoken, encoder in
                entry.stylizedFallbackPhonetic == encoder.fallbackSignature(for: spoken.normalized)
            }
        )
    }

    func testTokenLookupsFindTheSameEntriesInTheSameOrderAsAFullPass() async {
        var words = GeneratedWords(seed: 23)
        var found = 0

        for _ in 0..<12 {
            let matcher = makeMatcher(words: &words)
            let tokens = matcher.tokenize(words.text(from: matcher.allEntries, wordCount: 25))

            for (tokenCount, entryIndex) in matcher.entryIndexesByTokenCount {
                for (current, next) in zip(tokens, tokens.dropFirst()) {
                    let firstTokens = [current.normalized, current.normalized + next.normalized]
                    let withFirstToken = entryIndex.entries.filter { firstTokens.contains($0.tokens[0]) }
                    XCTAssertEqual(
                        entryIndex.entries(withAnyFirstToken: firstTokens).map(\.phrase),
                        withFirstToken.map(\.phrase)
                    )
                    found += withFirstToken.count

                    XCTAssertEqual(
                        entryIndex.containsPhrase(current.normalized),
                        entryIndex.entries.contains { $0.matchingNormalizedPhrases.contains(current.normalized) }
                    )

                    guard tokenCount > 1 else { continue }
                    let joined = current.normalized + next.normalized
                    let withLastToken = entryIndex.entries.filter { entry in
                        entry.tokens.last.map { joined.count > $0.count && joined.hasSuffix($0) } == true
                    }
                    XCTAssertEqual(
                        entryIndex.entries(withLastTokenEnding: joined).map(\.phrase),
                        withLastToken.map(\.phrase)
                    )
                    found += withLastToken.count
                }
            }
        }

        XCTAssertGreaterThan(found, 0)
    }

    /// Checks an entry that is scored although its sound alone is too different to qualify.
    private func assertShortlistKeepsEntry(
        _ phrase: String,
        pronouncedAs pronunciation: String,
        spokenToken: Int,
        in text: String,
        becauseOf hasOtherEvidence: (DictionaryMatcher.CompiledEntry, DictionaryMatcher.Token, PhoneticEncoder) -> Bool
    ) throws {
        let matcher = DictionaryMatcher(
            lexicon: FakeLexicon(pronunciations: [DictionaryTextNormalization.normalizedToken(phrase): pronunciation]),
            encoder: PhoneticEncoder(),
            scorer: .balanced
        )
        matcher.rebuildIndex(entries: [DictionaryEntry(phrase: phrase)])
        let entryIndex = try XCTUnwrap(matcher.entryIndexesByTokenCount[1])
        let entry = try XCTUnwrap(entryIndex.entries.first)
        let tokens = matcher.tokenize(text)
        let spoken = tokens[spokenToken]
        let observedForms = matcher.observedFormsForWindow(
            tokenCount: 1,
            window: [spoken],
            observedNormalized: spoken.normalized,
            observedPhonetic: spoken.phonetic
        )

        XCTAssertLessThan(
            matcher.scorer.similarity(lhs: spoken.phonetic, rhs: entry.phoneticPhrase),
            matcher.scorer.minimumPhoneticSimilarity
        )
        XCTAssertTrue(hasOtherEvidence(entry, spoken, matcher.encoder))
        XCTAssertNotNil(matcher.selectBestStandardCandidate(
            start: spokenToken,
            tokenCount: 1,
            tokens: tokens,
            text: text,
            candidates: matcher.standardCandidates(in: entryIndex, observedForms: observedForms),
            window: [spoken],
            observedNormalized: spoken.normalized,
            observedForms: observedForms
        ))
    }

    private func forEachWindow(
        in tokens: [DictionaryMatcher.Token],
        _ body: (_ start: Int, _ tokenCount: Int, _ window: [DictionaryMatcher.Token]) -> Void
    ) {
        for start in tokens.indices {
            for tokenCount in 1...4 where start + tokenCount <= tokens.count {
                body(start, tokenCount, Array(tokens[start..<(start + tokenCount)]))
            }
        }
    }

    private func makeMatcher(
        words: inout GeneratedWords,
        minimumPhoneticSimilarity: Double = ReplacementScorer.balanced.minimumPhoneticSimilarity
    ) -> DictionaryMatcher {
        let balanced = ReplacementScorer.balanced
        let matcher = DictionaryMatcher(
            lexicon: PronunciationLexicon.shared,
            encoder: PhoneticEncoder(),
            scorer: ReplacementScorer(
                textWeight: balanced.textWeight,
                phoneticWeight: balanced.phoneticWeight,
                contextWeight: balanced.contextWeight,
                ambiguityMargin: balanced.ambiguityMargin,
                commonWordOverrideThreshold: balanced.commonWordOverrideThreshold,
                minimumPhoneticSimilarity: minimumPhoneticSimilarity
            )
        )
        matcher.rebuildIndex(entries: words.entries(count: 60))
        return matcher
    }
}

private extension DictionaryMatcher {
    var allEntries: [CompiledEntry] {
        entryIndexesByTokenCount.keys.sorted().flatMap { entryIndexesByTokenCount[$0]?.entries ?? [] }
    }
}

/// Repeatable made-up entries, and text that says them slightly wrong.
private struct GeneratedWords {
    private static let letters = Array("aeioubcdfghjklmnprstvwxz")
    private static let endings = ["", "", "s", "'s", "x", "er"]

    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func entries(count: Int) -> [DictionaryEntry] {
        var phrases: [String] = []
        while phrases.count < count {
            switch next(below: 10) {
            case 0..<3: phrases.append(word())
            case 3..<5: phrases.append(word().capitalized + word().capitalized)
            case 5: phrases.append(phrases.isEmpty ? word() : phrases[next(below: phrases.count)])
            case 6: phrases.append("\(word()) \(next(below: 100))")
            case let kind: phrases.append((0..<(kind - 5)).map { _ in word() }.joined(separator: " "))
            }
        }
        return phrases.map { DictionaryEntry(phrase: $0) }
    }

    mutating func text(from entries: [DictionaryMatcher.CompiledEntry], wordCount: Int) -> String {
        (0..<wordCount).map { _ in
            next(below: 4) == 0 ? word() : misheard(entries[next(below: entries.count)].phrase)
        }.joined(separator: " ")
    }

    private mutating func misheard(_ phrase: String) -> String {
        var characters = Array(phrase)
        let position = next(below: characters.count)
        switch next(below: 5) {
        case 0: characters[position] = Self.letters[next(below: Self.letters.count)]
        case 1: characters.remove(at: position)
        case 2: characters.insert(" ", at: position)
        case 3: characters.removeAll { $0 == " " }
        default: break
        }
        return String(characters) + Self.endings[next(below: Self.endings.count)]
    }

    private mutating func word() -> String {
        String((0..<(2 + next(below: 7))).map { _ in Self.letters[next(below: Self.letters.count)] })
    }

    // SplitMix64, so a failure repeats on every run.
    private mutating func next(below limit: Int) -> Int {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return Int((mixed ^ (mixed >> 31)) % UInt64(limit))
    }
}
