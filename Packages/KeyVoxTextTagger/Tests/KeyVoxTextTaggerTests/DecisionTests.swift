import XCTest
import KeyVoxCore
@testable import KeyVoxTextTagger

final class DecisionTests: XCTestCase {
    func testAPeriodGoesOnlyAboveItsCutOffAndTheCapitalOnlyWhenLoweringWins() {
        let join = DictationTextTagEdit.replaceBoundary(wordIndex: 2, replacement: .space)
        let lower = DictationTextTagEdit.setCasing(wordIndex: 2, casing: .lowercase)
        func edits(_ probabilities: [Float], capitalized: Bool = true) -> [DictationTextTagEdit] {
            BoundaryHead.edits(probabilities, word: 2, capitalized: capitalized, threshold: 0.5)
        }
        XCTAssertEqual(edits([0.5, 0.3, 0.2]), [])
        XCTAssertEqual(edits([0.4, 0.4, 0.2]), [join, lower])
        XCTAssertEqual(edits([0.4, 0.2, 0.4]), [join])
        XCTAssertEqual(edits([0.4, 0.3, 0.3]), [join])
        XCTAssertEqual(edits([0.4, 0.4, 0.2], capitalized: false), [join])
    }

    func testACapitalGoesOnlyAboveItsCutOff() {
        XCTAssertNil(CasingHead.edit([0.5, 0.5], word: 1, threshold: 0.5))
        XCTAssertEqual(CasingHead.edit([0.4, 0.6], word: 1, threshold: 0.5), .setCasing(wordIndex: 1, casing: .lowercase))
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
