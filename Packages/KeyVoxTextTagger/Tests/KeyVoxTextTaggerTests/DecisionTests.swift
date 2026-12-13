import XCTest
import KeyVoxCore
@testable import KeyVoxTextTagger

final class DecisionTests: XCTestCase {
    func testOverlappingTiesDoNotDiscardIndependentProposals() {
        let proposals: [SoundAlikeHead.Proposal] = [
            .init(range: 2..<5, replacement: "A", confidence: 0.8),
            .init(range: 4..<7, replacement: "B", confidence: 0.8),
            .init(range: 0..<2, replacement: "C", confidence: 0.8),
            .init(range: 1..<4, replacement: "D", confidence: 0.7)
        ]
        XCTAssertEqual(SoundAlikeHead.resolve(proposals).map(\.range), [0..<2])
        XCTAssertEqual(SoundAlikeHead.resolve(proposals.reversed()).map(\.range), [0..<2])
    }

    func testStrictThresholdsAndOriginalWinsTies() {
        let limits = TextTaggerConfiguration.Thresholds(boundaryRemove: 0.5, boundaryComma: 0.4,
                                                         casing: 0.5, soundAlike: 0.5)
        XCTAssertNil(BoundaryHead.edit([0.2, 0.5, 0.3], word: 2, thresholds: limits))
        XCTAssertEqual(BoundaryHead.edit([0.2, 0.3, 0.5], word: 2, thresholds: limits),
                       .replaceBoundary(wordIndex: 2, replacement: .comma))
        XCTAssertNil([Float(0.5), 0.5].uniqueWinner(above: 0.4))
        XCTAssertNil([Float(0.2), 0.4, 0.4].uniqueWinner(above: 0.3))
        XCTAssertNil(CasingHead.edit([0.2, 0.5, 0.1, 0.2], word: 1, threshold: 0.5))
    }

    func testWindowPoolingMaximizesSmallerMarginIncludingTail() {
        let ranges = (0..<410).map { $0..<($0+7) }
        for range in ranges {
            let window = TransformerEncoder.window(length: 416, range: range, context: 256, stride: 64)
            func margin(_ start: Int) -> Int {
                min(range.lowerBound-start, start+256-range.upperBound)
            }
            XCTAssertEqual(margin(window), [0, 64, 128, 160].map(margin).max())
        }
    }

    func testUnsupportedRecognitionDoesNotFallThroughToConfiguredEnglish() {
        XCTAssertNil(TextTaggerLanguage(.init(asrLanguageCode: "de", configuredLanguageCode: "en")))
        XCTAssertNil(TextTaggerLanguage(.init(configuredLanguageCode: "auto")))
        XCTAssertEqual(TextTaggerLanguage(.init(configuredLanguageCode: "en-US")), .english)
    }
}
