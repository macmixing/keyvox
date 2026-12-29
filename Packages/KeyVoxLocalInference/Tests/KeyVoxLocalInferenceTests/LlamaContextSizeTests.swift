import XCTest
@testable import KeyVoxLocalInference

final class LlamaContextSizeTests: XCTestCase {
    private let initial = LlamaContextSize.initialTokenCount

    func testGrowsOnlyPastTheInitialSize() {
        let limit = initial * 32

        XCTAssertEqual(LlamaContextSize.tokenCount(holding: 0, limit: limit), initial)
        XCTAssertEqual(LlamaContextSize.tokenCount(holding: initial, limit: limit), initial)
        XCTAssertEqual(LlamaContextSize.tokenCount(holding: initial + 1, limit: limit), initial * 2)
        XCTAssertEqual(LlamaContextSize.tokenCount(holding: initial * 2 + 1, limit: limit), initial * 4)
    }

    func testNeverExceedsTheLimit() {
        let unevenLimit = initial * 3

        XCTAssertEqual(LlamaContextSize.tokenCount(holding: unevenLimit, limit: unevenLimit), unevenLimit)
        XCTAssertEqual(LlamaContextSize.tokenCount(holding: .max, limit: unevenLimit), unevenLimit)
        XCTAssertEqual(LlamaContextSize.tokenCount(holding: 0, limit: initial / 2), initial / 2)
    }
}
