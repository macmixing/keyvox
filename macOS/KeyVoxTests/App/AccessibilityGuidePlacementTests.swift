import CoreGraphics
import XCTest
@testable import KeyVox

final class AccessibilityGuidePlacementTests: XCTestCase {
    private let panelSize = CGSize(width: 300, height: 400)
    private let visibleFrame = CGRect(x: 0, y: 0, width: 1700, height: 1000)

    func testSitsOnTheRightWhenThereIsRoom() {
        let settings = CGRect(x: 300, y: 200, width: 740, height: 670)
        let panel = panelFrame(beside: settings)

        XCTAssertEqual(panel.minX, settings.maxX + AccessibilityGuidePlacement.gap)
        XCTAssertEqual(panel.maxY, settings.maxY)
    }

    func testMovesToTheLeftWhenTheRightIsTooNarrow() {
        let settings = CGRect(x: 900, y: 200, width: 740, height: 670)
        let panel = panelFrame(beside: settings)

        XCTAssertEqual(panel.maxX, settings.minX - AccessibilityGuidePlacement.gap)
    }

    func testStaysOnScreenWhenNeitherSideHasRoom() {
        let settings = CGRect(x: 100, y: 0, width: 1500, height: 300)

        XCTAssertTrue(visibleFrame.contains(panelFrame(beside: settings)))
    }

    private func panelFrame(beside settingsFrame: CGRect) -> CGRect {
        CGRect(
            origin: AccessibilityGuidePlacement.origin(
                panelSize: panelSize,
                settingsFrame: settingsFrame,
                visibleFrame: visibleFrame
            ),
            size: panelSize
        )
    }
}
