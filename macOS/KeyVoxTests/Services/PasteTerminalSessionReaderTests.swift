import XCTest
@testable import KeyVox

@MainActor
final class PasteTerminalSessionDetectorTests: XCTestCase {
    func testOnlyAppsThatDeclareAShellRoleAreTerminals() {
        XCTAssertTrue(PasteTerminalSessionDetector.declaresShellRole([
            "CFBundleDocumentTypes": [["CFBundleTypeRole": "Editor"], ["CFBundleTypeRole": "Shell"]]
        ]))
        XCTAssertFalse(PasteTerminalSessionDetector.declaresShellRole([
            "CFBundleDocumentTypes": [["CFBundleTypeRole": "Editor"]]
        ]))
        XCTAssertFalse(PasteTerminalSessionDetector.declaresShellRole([:]))
    }

    func testSessionIsFoundThroughHelperProcesses() {
        let processes = [
            process(10, parent: 1),
            process(11, parent: 10),
            process(12, parent: 11, hasTerminal: true)
        ]

        XCTAssertTrue(PasteTerminalSessionDetector.hasDescendantWithTerminal(of: 10, in: processes))
    }

    func testSessionsOfOtherAppsDoNotCount() {
        let processes = [
            process(10, parent: 1),
            process(11, parent: 10),
            process(20, parent: 1),
            process(21, parent: 20, hasTerminal: true)
        ]

        XCTAssertFalse(PasteTerminalSessionDetector.hasDescendantWithTerminal(of: 10, in: processes))
    }

    func testProcessThatIsItsOwnParentDoesNotLoop() {
        let processes = [process(0, parent: 0), process(1, parent: 0)]

        XCTAssertFalse(PasteTerminalSessionDetector.hasDescendantWithTerminal(of: 0, in: processes))
    }

    private func process(
        _ processID: pid_t,
        parent parentID: pid_t,
        hasTerminal: Bool = false
    ) -> PasteTerminalSessionDetector.RunningProcess {
        PasteTerminalSessionDetector.RunningProcess(
            processID: processID,
            parentID: parentID,
            hasTerminal: hasTerminal
        )
    }
}
