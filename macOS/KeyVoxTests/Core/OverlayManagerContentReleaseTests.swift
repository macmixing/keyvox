import AppKit
import XCTest
@testable import KeyVox

@MainActor
final class OverlayManagerContentReleaseTests: XCTestCase {
    private let manager = OverlayManager.shared
    private let timeout: TimeInterval = 5

    override func setUp() {
        super.setUp()
        hideAndWaitForRelease()
    }

    override func tearDown() {
        hideAndWaitForRelease()
        super.tearDown()
    }

    func testHideReleasesContentOnceThePanelLeavesTheScreen() throws {
        manager.show(recorder: AudioRecorder())
        let panel = try XCTUnwrap(overlayPanel)

        manager.hide()

        XCTAssertTrue(panel.isVisible)
        XCTAssertNotNil(panel.contentView)
        XCTAssertTrue(waitUntil { panel.contentView == nil })
        XCTAssertFalse(panel.isVisible)
    }

    func testHideInTheSameTurnAsShowReleasesTheContent() {
        weak var content: NSView?
        autoreleasepool {
            manager.show(recorder: AudioRecorder())
            manager.hide()
            content = overlayPanel?.contentView
        }

        XCTAssertNotNil(content)
        XCTAssertTrue(waitUntil { content == nil })
        XCTAssertEqual(overlayPanel?.isVisible, false)
    }

    func testShowDuringHideKeepsTheNewContent() throws {
        manager.show(recorder: AudioRecorder())
        manager.hide()
        manager.show(recorder: AudioRecorder())
        let panel = try XCTUnwrap(overlayPanel)
        let content = try XCTUnwrap(panel.contentView)

        XCTAssertFalse(waitUntil(timeout: 1) { panel.contentView !== content || !panel.isVisible })
    }

    func testCyclePillDuringHideReleasesOnlyTheRecordingContent() throws {
        manager.show(recorder: AudioRecorder())
        let panel = try XCTUnwrap(overlayPanel)
        manager.hide()

        manager.showVibeCyclePill(title: UUID().uuidString, duration: nil)

        XCTAssertTrue(waitUntil { panel.contentView == nil })
        XCTAssertTrue(manager.isVibeCyclePillVisible)
    }

    func testHandoffDuringHideKeepsTheStandalonePillForTheCyclePill() throws {
        manager.showVibePill(title: UUID().uuidString, duration: nil)
        let panel = try XCTUnwrap(overlayPanel)
        manager.hide()

        XCTAssertTrue(manager.prepareVibePillCycleHandoff())
        XCTAssertFalse(waitUntil(timeout: 1) { panel.contentView == nil || !panel.isVisible })

        manager.showVibeCyclePill(title: UUID().uuidString, duration: nil)
        XCTAssertTrue(manager.isVibeCyclePillVisible)
        XCTAssertFalse(waitUntil(timeout: 1) { panel.contentView == nil || !panel.isVisible })
    }

    private var overlayPanel: OverlayPanel? {
        NSApp.windows.lazy.compactMap { $0 as? OverlayPanel }.first
    }

    private func hideAndWaitForRelease() {
        manager.hide()
        _ = waitUntil { self.overlayPanel?.contentView == nil }
    }

    private func waitUntil(timeout: TimeInterval? = nil, _ condition: () -> Bool) -> Bool {
        let deadline = Date(timeIntervalSinceNow: timeout ?? self.timeout)
        while !condition() {
            guard Date() < deadline else { return false }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        }
        return true
    }
}
