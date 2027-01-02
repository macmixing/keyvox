import KeyVoxLinguistics
import XCTest

final class RegionNamesTests: XCTestCase {
    func testOnlyAWholeNameWithItsCapitalsBeginsAText() {
        for text in ["Ohio", "Ohio now.", "New Zealand, where they live", "TX."] {
            XCTAssertTrue(RegionNames.begin(text), text)
        }
        for text in ["", "Ohioans", "ohio", "Boston", "Anna and Ohio"] {
            XCTAssertFalse(RegionNames.begin(text), text)
        }
    }
}
