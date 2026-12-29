import AppKit
import XCTest
@testable import KeyVox

@MainActor
final class PasteClipboardReadSessionTests: XCTestCase {
    private let text = "payload"

    func testOfferingKeepsChangeCountTypesAndText() throws {
        let pasteboard = makePasteboard()
        let changeCount = pasteboard.changeCount
        let types = pasteboard.types

        let session = try XCTUnwrap(makeSession(on: pasteboard, observesEveryRead: false))

        XCTAssertEqual(pasteboard.changeCount, changeCount)
        XCTAssertEqual(pasteboard.types, types)
        XCTAssertEqual(session.reads, PasteClipboardReads())
        XCTAssertEqual(pasteboard.string(forType: .string), text)
        session.finish()
        XCTAssertEqual(pasteboard.changeCount, changeCount)
        XCTAssertEqual(pasteboard.types, types)
        XCTAssertEqual(pasteboard.string(forType: .string), text)
    }

    func testReadIsCreditedToTheTargetOnlyWhileItWaitsForTheText() throws {
        let targetPasteboard = makePasteboard()
        let target = try XCTUnwrap(makeSession(on: targetPasteboard, observesEveryRead: false, isTargetWaiting: true))
        _ = targetPasteboard.string(forType: .string)
        XCTAssertEqual(target.reads, PasteClipboardReads(byTarget: 1))

        let otherPasteboard = makePasteboard()
        let other = try XCTUnwrap(makeSession(on: otherPasteboard, observesEveryRead: false, isTargetWaiting: false))
        _ = otherPasteboard.string(forType: .string)
        XCTAssertEqual(other.reads, PasteClipboardReads(byOthers: 1))
        target.finish()
        other.finish()
    }

    func testEveryReadIsCountedWhenAskedFor() async throws {
        let pasteboard = makePasteboard()
        let session = try XCTUnwrap(makeSession(on: pasteboard, observesEveryRead: true))

        for _ in 0..<3 {
            XCTAssertEqual(pasteboard.string(forType: .string), text)
            await Self.finishCurrentRunLoopPass()
        }

        XCTAssertEqual(session.reads.byTarget, 3)
        session.finish()
    }

    func testFinishLeavesNewerClipboardContentAlone() throws {
        let pasteboard = makePasteboard()
        let session = try XCTUnwrap(makeSession(on: pasteboard, observesEveryRead: false))
        pasteboard.clearContents()
        pasteboard.setString("newer", forType: .string)

        session.finish()

        XCTAssertEqual(pasteboard.string(forType: .string), "newer")
    }

    func testSessionNeedsTheTextToBeOnTheClipboard() {
        let pasteboard = makePasteboard()
        pasteboard.clearContents()
        pasteboard.setString("something else", forType: .string)

        XCTAssertNil(makeSession(on: pasteboard, observesEveryRead: false))
    }

    func testSessionIsNotStartedFromTheThreadThatServesTheReads() {
        XCTAssertNil(
            PasteClipboardReadSession.start(
                text: text,
                targetProcessID: ProcessInfo.processInfo.processIdentifier,
                observesEveryRead: false,
                pasteboard: makePasteboard()
            )
        )
    }

    private func makePasteboard() -> NSPasteboard {
        let pasteboard = NSPasteboard.withUniqueName()
        addTeardownBlock { @MainActor in pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        return pasteboard
    }

    private func makeSession(
        on pasteboard: NSPasteboard,
        observesEveryRead: Bool,
        isTargetWaiting: Bool = true
    ) -> PasteClipboardReadSession? {
        PasteClipboardReadSession(
            text: text,
            observesEveryRead: observesEveryRead,
            pasteboard: pasteboard,
            isTargetWaiting: { _ in isTargetWaiting }
        )
    }

    private static func finishCurrentRunLoopPass() async {
        await withCheckedContinuation { continuation in
            CFRunLoopPerformBlock(CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue) { continuation.resume() }
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }
    }
}
