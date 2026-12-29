import XCTest
@testable import KeyVoxCore

final class TimeExpressionNormalizerTests: LinguisticAnalyzerTestCase {
    private let normalizer = TimeExpressionNormalizer()

    func testWritesADottedTimeBeforeADaypartWithAColon() {
        XCTAssertEqual(normalizer.normalize(in: "The meeting is at 4.45 this afternoon."), "The meeting is at 4:45 this afternoon.")
        XCTAssertEqual(normalizer.normalize(in: "Dinner is 7.30 tonight."), "Dinner is 7:30 tonight.")
    }

    func testKeepsAValueBeforeADaypart() {
        let text = "The temperature was 4.45 this morning."
        XCTAssertEqual(normalizer.normalize(in: text), text)
    }
}
