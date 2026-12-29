import XCTest
@testable import KeyVox

@MainActor
final class PasteTerminalSessionReaderTests: XCTestCase {
    func testOnlyAppsThatDeclareAShellRoleAreTerminals() {
        XCTAssertTrue(PasteTerminalSessionReader.declaresShellRole([
            "CFBundleDocumentTypes": [["CFBundleTypeRole": "Editor"], ["CFBundleTypeRole": "Shell"]]
        ]))
        XCTAssertFalse(PasteTerminalSessionReader.declaresShellRole([
            "CFBundleDocumentTypes": [["CFBundleTypeRole": "Editor"]]
        ]))
        XCTAssertFalse(PasteTerminalSessionReader.declaresShellRole([:]))
    }

    func testProcessesAreFoundThroughHelpersAndOnlyBelowTheApp() {
        let processes = [process(10, parent: 1), process(11, parent: 10), process(12, parent: 11), process(20, parent: 1)]

        XCTAssertEqual(PasteTerminalSessionReader.descendants(of: [10], in: processes), [10, 11, 12])
    }

    func testProcessThatIsItsOwnParentDoesNotLoop() {
        let processes = [process(0, parent: 0), process(1, parent: 0)]

        XCTAssertEqual(PasteTerminalSessionReader.descendants(of: [0], in: processes), [0, 1])
    }

    func testAppThatIsNoTerminalHasNoSessions() {
        XCTAssertNil(PasteTerminalSessionReader(processID: ProcessInfo.processInfo.processIdentifier))
    }

    private func process(_ processID: pid_t, parent parentID: pid_t) -> PasteTerminalSessionReader.RunningProcess {
        PasteTerminalSessionReader.RunningProcess(processID: processID, parentID: parentID, terminal: -1)
    }
}
