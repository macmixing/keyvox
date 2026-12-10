import XCTest
@testable import KeyVoxClips

final class ClipGridColumnsTests: XCTestCase {
    func testTwoColumnsFromTheMinimumWidthOn() {
        let minimum = ClipGridColumns.minimumTwoColumnWidth
        XCTAssertEqual(ClipGridColumns.count(forScreenWidth: minimum), 2)
        XCTAssertEqual(ClipGridColumns.count(forScreenWidth: minimum * 2), 2)
    }

    func testOneColumnBelowTheMinimumWidth() {
        let minimum = ClipGridColumns.minimumTwoColumnWidth
        XCTAssertEqual(ClipGridColumns.count(forScreenWidth: minimum - 1), 1)
        XCTAssertEqual(ClipGridColumns.count(forScreenWidth: 0), 1)
    }
}
