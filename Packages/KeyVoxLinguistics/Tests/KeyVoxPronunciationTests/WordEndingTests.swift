import XCTest
@testable import KeyVoxPronunciation

final class WordEndingTests: XCTestCase {
    func testPluralAfterAHissTakesAnExtraSyllable() {
        XCTAssertEqual(WordEnding.plural.added(to: "fox"), "foxes")
        XCTAssertEqual(WordEnding.plural.added(to: "Church"), "Churches")
        XCTAssertEqual(WordEnding.plural.added(to: "cat"), "cats")
        XCTAssertNil(WordEnding.plural.added(to: "glass"))
    }

    func testVerbStemsFollowTheSpellingOfTheEnding() {
        XCTAssertTrue(WordEnding.verbStems(of: "walked").contains("walk"))
        XCTAssertTrue(WordEnding.verbStems(of: "baking").contains("bake"))
        XCTAssertTrue(WordEnding.verbStems(of: "stopped").contains("stop"))
        // A word in "e" takes only the "d", so this is no form of it.
        XCTAssertFalse(WordEnding.verbStems(of: "cafeed").contains("cafe"))
        XCTAssertEqual(WordEnding.verbStems(of: "table"), [])
    }
}
