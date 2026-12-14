import XCTest
import KeyVoxCore
@testable import KeyVoxTextTagger

final class DecisionTests: XCTestCase {
    func testJoinsAndLowercasesOnlyAboveStrictCutoffsAndNeverAddsMarksOrCapitals() {
        XCTAssertNil(BoundaryHead.edit([0.5, 0.25, 0.25], word: 2, cutoff: 0.5))
        XCTAssertEqual(BoundaryHead.edit([0.4, 0.1, 0.5], word: 2, cutoff: 0.5),
                       .replaceBoundary(wordIndex: 2, replacement: .space))
        XCTAssertNil(CasingHead.edit([0.2, 0.5, 0.1, 0.2], word: 1, cutoff: 0.5))
        XCTAssertEqual(CasingHead.edit([0.1, 0.6, 0.2, 0.1], word: 1, cutoff: 0.5),
                       .setCasing(wordIndex: 1, casing: .lowercase))
        XCTAssertNil(CasingHead.edit([0.0, 0.0, 1.0, 0.0], word: 1, cutoff: 0.0))
        XCTAssertNil(CasingHead.edit([0.0, 1.0, 0.0, 0.0], word: 1, cutoff: 1.0))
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
