import XCTest
@testable import KeyVox

@MainActor
final class PasteTerminalInputMonitorTests: XCTestCase {
    private let payload = "payload"
    private var payloadByteCount: Int64 { Int64(payload.utf8.count) }

    func testSessionThatStaysTheSameReceivedNothing() {
        let (monitor, _) = makeMonitor()

        XCTAssertFalse(monitor.didSessionReceiveText())
    }

    func testTextWaitingForAProgramThatDoesNotReadWasReceived() {
        let (monitor, reader) = makeMonitor()
        reader.states[1]?.bytesHandledByApp += payloadByteCount

        XCTAssertTrue(monitor.didSessionReceiveText())
    }

    func testLessThanTheTextWasNotReceived() {
        let (monitor, reader) = makeMonitor()
        reader.states[1]?.bytesHandledByApp += payloadByteCount - 1

        XCTAssertFalse(monitor.didSessionReceiveText())
    }

    func testTextThatAProgramReadWasReceivedEvenWhileItWritesOutput() {
        let (monitor, reader) = makeMonitor()
        reader.states[2]?.bytesHandledByApp += payloadByteCount * 50
        reader.states[2]?.lastProgramRead += 1
        reader.states[2]?.lastProgramWrite += 1

        XCTAssertTrue(monitor.didSessionReceiveText())
    }

    func testOutputOfABusyProgramIsNoReceivedText() {
        let (monitor, reader) = makeMonitor()
        reader.states[2]?.bytesHandledByApp += payloadByteCount * 50
        reader.states[2]?.lastProgramWrite += 1
        monitor.noteBytesHandledByApp(from: [2: 0], to: [2: payloadByteCount * 50])

        XCTAssertFalse(monitor.didSessionReceiveText())
    }

    func testTextSentToABusyProgramStandsOutFromItsOutput() {
        let (monitor, reader) = makeMonitor()
        reader.states[2]?.bytesHandledByApp += payloadByteCount * 50
        reader.states[2]?.lastProgramWrite += 1
        monitor.noteBytesHandledByApp(from: [2: 10], to: [2: 10 + payloadByteCount])

        XCTAssertTrue(monitor.didSessionReceiveText())
    }

    func testSessionOpenedDuringThePasteDoesNotCount() {
        let (monitor, reader) = makeMonitor()
        reader.states[3] = PasteTerminalSessionState(bytesHandledByApp: payloadByteCount)

        XCTAssertFalse(monitor.didSessionReceiveText())
    }

    private func makeMonitor() -> (PasteTerminalInputMonitor, StubSessionReader) {
        let reader = StubSessionReader()
        return (PasteTerminalInputMonitor(text: payload, reader: reader), reader)
    }
}

private final class StubSessionReader: PasteTerminalSessionReading {
    var states: [UInt32: PasteTerminalSessionState] = [1: .init(), 2: .init(bytesHandledByApp: 500)]

    func sessionStates() -> [UInt32: PasteTerminalSessionState] { states }
    func bytesHandledByApp() -> [UInt32: Int64] { states.mapValues(\.bytesHandledByApp) }
}
