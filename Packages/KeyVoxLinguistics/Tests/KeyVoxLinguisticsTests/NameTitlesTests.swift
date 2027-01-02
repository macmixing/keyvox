import KeyVoxLinguistics
import XCTest

final class NameTitlesTests: XCTestCase {
    func testWordsBeforeANameAreToldFromPartsOfIt() {
        for word in ["mr", "dr", "professor", "uncle", "miss", "sir", "king", "monday"] {
            XCTAssertTrue(NameTitles.contains(word), word)
        }
        for word in ["new", "san", "saint", "jordan", "hunter"] {
            XCTAssertFalse(NameTitles.contains(word), word)
        }
    }
}
