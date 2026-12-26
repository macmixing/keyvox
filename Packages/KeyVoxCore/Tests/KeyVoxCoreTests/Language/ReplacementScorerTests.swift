import Foundation
import XCTest
@testable import KeyVoxCore

final class ReplacementScorerTests: LinguisticAnalyzerTestCase {
    func testThresholdsMatchBalancedPolicy() {
        let scorer = ReplacementScorer.balanced
        XCTAssertTrue(scorer.threshold(for: 1) == 0.90)
        XCTAssertTrue(scorer.threshold(for: 2) == 0.80)
        XCTAssertTrue(scorer.threshold(for: 3) == 0.78)
        XCTAssertTrue(scorer.threshold(for: 4) == 0.78)
    }

    func testAmbiguityMarginIsConfigured() {
        let scorer = ReplacementScorer.balanced
        XCTAssertTrue(scorer.ambiguityMargin == 0.05)
        XCTAssertTrue(scorer.commonWordOverrideThreshold == 0.94)
        XCTAssertEqual(scorer.minimumPhoneticSimilarity, 0.65)
    }

    func testSimilarityReturnsOneForExactAndLessForNearMatch() {
        let scorer = ReplacementScorer.balanced
        XCTAssertTrue(scorer.similarity(lhs: "esposito", rhs: "esposito") == 1)
        XCTAssertTrue(scorer.similarity(lhs: "espicito", rhs: "esposito") < 1)
    }

    func testSimilarityMeasuresShortASCIITextLikeAnyOtherText() {
        // Swapping every letter for one outside ASCII keeps the edits and leaves the short ASCII measurement.
        let counterparts: [Character: Character] = ["a": "α", "b": "β", "c": "γ", "d": "δ"]
        func texts(length: Int) -> [String] {
            (0..<length).reduce([""]) { shorter, _ in
                shorter.flatMap { text in counterparts.keys.sorted().map { text + String($0) } }
            }
        }
        let short = (1...3).flatMap(texts(length:))
        let long = [62, 63, 64, 65].flatMap { length in
            ["abcd", "dcab", "aabd"].map { String(String(repeating: $0, count: 17).prefix(length)) }
        }
        let scorer = ReplacementScorer.balanced

        for (lhs, rhs) in short.flatMap({ lhs in short.map { (lhs, $0) } })
            + long.flatMap({ lhs in (long + short.prefix(20)).map { (lhs, $0) } }) {
            XCTAssertEqual(
                scorer.similarity(lhs: lhs, rhs: rhs),
                scorer.similarity(
                    lhs: String(lhs.map { counterparts[$0] ?? $0 }),
                    rhs: String(rhs.map { counterparts[$0] ?? $0 })
                ),
                "\(lhs) and \(rhs)"
            )
        }
    }

    func testSimilarityCountsACarriageReturnAndLineFeedAsOneCharacter() {
        XCTAssertEqual(ReplacementScorer.balanced.similarity(lhs: "a\r\nb", rhs: "ab"), 1 - 1.0 / 3.0)
    }

    func testScoreBlendsTextPhoneticAndContext() {
        let scorer = ReplacementScorer.balanced
        let withContext = scorer.score(
            observedText: "dom espicito",
            observedPhonetic: "D N ESPST",
            candidateText: "dom esposito",
            candidatePhonetic: "D N ESPST",
            previousToken: "hi",
            nextToken: "today"
        )

        let withoutContext = scorer.score(
            observedText: "dom espicito",
            observedPhonetic: "D N ESPST",
            candidateText: "dom esposito",
            candidatePhonetic: "D N ESPST",
            previousToken: nil,
            nextToken: nil
        )

        XCTAssertTrue(withContext.final > withoutContext.final)
    }

    func testPhoneticGateRejectsNonExactTextWithWeakPhonetics() {
        let scorer = ReplacementScorer.balanced

        XCTAssertFalse(
            scorer.hasRequiredPhoneticSimilarity(
                observedText: "overboard",
                candidateText: "cueboard",
                phoneticSimilarity: 0.5
            )
        )
    }

    func testPhoneticGateAllowsExactTextRegardlessOfPronunciationCoverage() {
        XCTAssertTrue(
            ReplacementScorer.balanced.hasRequiredPhoneticSimilarity(
                observedText: "cueboard",
                candidateText: "cueboard",
                phoneticSimilarity: 0
            )
        )
    }
}
