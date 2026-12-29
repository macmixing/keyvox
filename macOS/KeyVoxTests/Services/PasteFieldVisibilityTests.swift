import CoreGraphics
import XCTest
@testable import KeyVox

@MainActor
final class PasteFieldVisibilityTests: XCTestCase {
    private let window = CGRect(x: 100, y: 100, width: 800, height: 600)

    func testFieldInsideTheWindowShowsItsText() {
        let field = CGRect(x: 120, y: 140, width: 160, height: 20)

        XCTAssertTrue(PasteFieldVisibility.canShowText(fieldFrame: field, windowFrame: window))
        XCTAssertTrue(PasteFieldVisibility.canShowText(fieldFrame: field, windowFrame: nil))
    }

    func testFieldTooSmallForACharacterIsHidden() {
        let field = CGRect(x: 120, y: 140, width: 1, height: 20)

        XCTAssertFalse(PasteFieldVisibility.canShowText(fieldFrame: field, windowFrame: window))
    }

    func testFieldOutsideTheWindowIsHidden() {
        let field = CGRect(x: -9_000, y: 140, width: 160, height: 20)

        XCTAssertFalse(PasteFieldVisibility.canShowText(fieldFrame: field, windowFrame: window))
    }
}
