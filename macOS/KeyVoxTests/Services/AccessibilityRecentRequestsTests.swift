import XCTest
@testable import KeyVox

final class AccessibilityRecentRequestsTests: XCTestCase {
    private let identifier = "test.app"

    func testFindsTheAppAmongOtherRequests() {
        let stored = [["bundleIdentifier": "other.app"], ["bundleIdentifier": identifier]]

        XCTAssertTrue(AccessibilityRecentRequests.includes(bundleIdentifier: identifier, in: stored))
    }

    func testMissingAppIsNotListed() {
        let stored = [["bundleIdentifier": "other.app"]]

        XCTAssertFalse(AccessibilityRecentRequests.includes(bundleIdentifier: identifier, in: stored))
    }

    func testMissingOrUnexpectedListFallsBackToNotListed() {
        XCTAssertFalse(AccessibilityRecentRequests.includes(bundleIdentifier: identifier, in: nil))
        XCTAssertFalse(AccessibilityRecentRequests.includes(bundleIdentifier: identifier, in: identifier))
    }
}
