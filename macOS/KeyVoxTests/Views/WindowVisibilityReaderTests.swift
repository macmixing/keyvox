import AppKit
import XCTest
@testable import KeyVox

@MainActor
final class WindowVisibilityReaderTests: XCTestCase {
    func testReportsVisibilityOfTheWindowItIsAddedTo() {
        var reports: [Bool] = []
        let window = OcclusionStubWindow(isShown: true)

        window.contentView?.addSubview(WindowVisibilityView { reports.append($0) })

        XCTAssertEqual(reports, [true])
    }

    func testFollowsWindowAsItIsHiddenAndShownAgain() {
        var reports: [Bool] = []
        let window = OcclusionStubWindow(isShown: false)
        window.contentView?.addSubview(WindowVisibilityView { reports.append($0) })
        XCTAssertEqual(reports, [])

        window.setShown(true)
        window.setShown(false)
        window.setShown(true)

        XCTAssertEqual(reports, [true, false, true])
    }

    func testReportsOnlyChanges() {
        var reports: [Bool] = []
        let window = OcclusionStubWindow(isShown: true)
        window.contentView?.addSubview(WindowVisibilityView { reports.append($0) })

        window.setShown(true)

        XCTAssertEqual(reports, [true])
    }

    func testReportsHiddenWhenRemovedFromItsWindow() {
        var reports: [Bool] = []
        let window = OcclusionStubWindow(isShown: true)
        let view = WindowVisibilityView { reports.append($0) }
        window.contentView?.addSubview(view)

        view.removeFromSuperview()
        window.setShown(false)
        window.setShown(true)

        XCTAssertEqual(reports, [true, false])
    }

    func testFollowsOnlyItsCurrentWindow() {
        var reports: [Bool] = []
        let firstWindow = OcclusionStubWindow(isShown: true)
        let secondWindow = OcclusionStubWindow(isShown: true)
        let view = WindowVisibilityView { reports.append($0) }
        firstWindow.contentView?.addSubview(view)
        secondWindow.contentView?.addSubview(view)
        reports.removeAll()

        firstWindow.setShown(false)
        XCTAssertEqual(reports, [])

        secondWindow.setShown(false)
        XCTAssertEqual(reports, [false])
    }

    func testDoesNotInterceptClicks() {
        let view = WindowVisibilityView { _ in }
        view.frame = NSRect(x: 0, y: 0, width: 10, height: 10)

        XCTAssertNil(view.hitTest(NSPoint(x: 5, y: 5)))
    }
}

private final class OcclusionStubWindow: NSWindow {
    private var isShown: Bool

    init(isShown: Bool) {
        self.isShown = isShown
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.borderless],
            backing: .buffered,
            defer: true
        )
        isReleasedWhenClosed = false
    }

    override var occlusionState: NSWindow.OcclusionState {
        isShown ? .visible : []
    }

    func setShown(_ isShown: Bool) {
        self.isShown = isShown
        NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: self)
    }
}
