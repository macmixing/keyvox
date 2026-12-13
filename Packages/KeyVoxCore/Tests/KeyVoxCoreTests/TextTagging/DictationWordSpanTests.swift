import Foundation
import KeyVoxCore
import XCTest

final class DictationWordSpanTests: XCTestCase {
    func testUnicodeWordOffsetsAndGapsMatchTraining() {
        let text = "🧭É’ß_Ⅳ2.\n\nΔ? Z!ñ… A... “B” C?! D"
        let source = text as NSString
        let words = DictationWordSpan.tokenize(text)
        XCTAssertEqual(words.map { source.substring(with: $0.range) },
                       ["É’ß", "Ⅳ2", "Δ", "Z", "ñ", "A", "B", "C", "D"])
        XCTAssertEqual(words.first?.range, NSRange(location: 2, length: 3))
        XCTAssertEqual(words.map { $0.boundary.map(source.substring(with:)) },
                       [nil, nil, ".\n\n", "? ", "!", nil, nil, nil, nil])
        XCTAssertEqual(words.indices.filter { words[$0].followsEllipsis }, [5, 6])
    }

    func testPairedQuotesStayOutsideEvenWhenLexiconAcceptsEveryKey() {
        let text = "'A’B' ‘C D’ 'E' ‘F’"
        let words = DictationWordSpan.tokenize(text) { _ in
            XCTFail("Paired quotes must not be queried as part of a word")
            return true
        }
        XCTAssertEqual(words.map { (text as NSString).substring(with: $0.range) }, ["A’B", "C", "D", "E", "F"])
    }

    func testLexiconGetsFoldedKeysAndRangesKeepOriginalApostrophes() {
        let text = "’ßA\nÉ’\n'X\nY'"
        let source = text as NSString
        let keys: Set<String> = ["'ssa", "é'"]
        let words = DictationWordSpan.tokenize(text, includesApostrophe: keys.contains)
        XCTAssertEqual(words.map { source.substring(with: $0.range) }, ["’ßA", "É’", "X", "Y"])
        XCTAssertEqual(DictationWordSpan.tokenize(text).map { source.substring(with: $0.range) },
                       ["ßA", "É", "X", "Y"])
    }

    func testNoBoundaryBeforeFirstWord() {
        XCTAssertNil(DictationWordSpan.tokenize("! A").first?.boundary)
        XCTAssertEqual(DictationWordSpan.tokenize("... A").first?.followsEllipsis, true)
        XCTAssertTrue(DictationWordSpan.tokenize("... 🧭").isEmpty)
    }
}
