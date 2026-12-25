import ApplicationServices
import XCTest
@testable import KeyVox

@MainActor
final class PasteDeliveryCheckTests: XCTestCase {
    private let payload = "payload"

    func testDrawnContentTakesTextOnlyOnceTargetReadsItAsOftenAsNeeded() {
        let surface = PasteTargetFocus(kind: .surface, clipboardReadsPerPaste: 2)

        XCTAssertFalse(makeCheck(initial: surface, reads: .init(byTarget: 1, byOthers: 5)).didUnreadableContentTakeText())
        XCTAssertTrue(makeCheck(initial: surface, reads: .init(byTarget: 2)).didUnreadableContentTakeText())
    }

    func testFocusThatMovedFromDrawnContentToOtherTextTookNothing() {
        let check = makeCheck(
            initial: PasteTargetFocus(kind: .surface, clipboardReadsPerPaste: 1),
            current: textFocus(value: "file content", caret: 0),
            reads: .init(byTarget: 1)
        )

        XCTAssertFalse(check.didUnreadableContentTakeText())
        XCTAssertTrue(check.rulesOutInsertion(observedAs: .structuralInsertionObserved))
        XCTAssertFalse(check.didTextArriveAtFocus())
    }

    func testReadsByOtherAppsNeverCountAsDelivery() {
        let surface = PasteTargetFocus(kind: .surface, clipboardReadsPerPaste: 1)
        let check = makeCheck(initial: surface, reads: .init(byOthers: 3))

        XCTAssertFalse(check.didUnreadableContentTakeText())
        XCTAssertFalse(check.didTextArriveAtFocus())
        XCTAssertTrue(check.rulesOutInsertion(observedAs: .none))
        XCTAssertTrue(check.rulesOutInsertion(observedAs: .structuralInsertionObserved))
    }

    func testTerminalTakesTextOnlyWhenOneOfItsSessionsReceivesIt() {
        let surface = PasteTargetFocus(kind: .surface, clipboardReadsPerPaste: 1)

        func makeTerminalCheck(sentByteCount: Int64) -> PasteDeliveryCheck {
            let reader = StubTerminalSessionReader()
            let monitor = PasteTerminalInputMonitor(text: payload, reader: reader)
            reader.sentByteCount = sentByteCount
            return makeCheck(initial: surface, reads: .init(byTarget: 1), terminalInput: monitor)
        }

        XCTAssertFalse(makeTerminalCheck(sentByteCount: 0).didUnreadableContentTakeText())
        XCTAssertFalse(makeTerminalCheck(sentByteCount: 0).didTextArriveAtFocus())
        XCTAssertTrue(makeTerminalCheck(sentByteCount: 7).didUnreadableContentTakeText())
        XCTAssertTrue(makeTerminalCheck(sentByteCount: 7).didTextArriveAtFocus())
    }

    func testReadableTextIsNotTreatedAsUnreadableContent() {
        let check = makeCheck(initial: textFocus(value: "", caret: 0), reads: .init(byTarget: 1))

        XCTAssertFalse(check.didUnreadableContentTakeText())
    }

    func testUnchangedTextIsNoArrivalEvenWhenItAlreadyEndsWithTheSameWords() {
        let focus = textFocus(value: payload, caret: 7)
        let check = makeCheck(initial: focus, reads: .init(byTarget: 1))

        XCTAssertFalse(check.didTextArriveAtFocus())
        XCTAssertTrue(check.rulesOutInsertion(observedAs: .structuralInsertionObserved))
    }

    func testTextThatShowsUpLateArrivesWithoutAnyCaretInformation() {
        let check = makeCheck(
            initial: textFocus(value: "line ", caret: nil),
            current: textFocus(value: "line " + payload, caret: nil),
            reads: .init(byTarget: 1)
        )

        XCTAssertTrue(check.didTextArriveAtFocus())
        XCTAssertFalse(check.rulesOutInsertion(observedAs: .structuralInsertionObserved))
    }

    func testChangedTextWithoutAnyReadByTheTargetIsNoArrival() {
        let check = makeCheck(
            initial: textFocus(value: "line ", caret: nil),
            current: textFocus(value: "line typed", caret: nil),
            reads: .init()
        )

        XCTAssertFalse(check.didTextArriveAtFocus())
        XCTAssertTrue(check.rulesOutInsertion(observedAs: .structuralInsertionObserved))
    }

    func testFieldThatTakesTextAndStaysEmptyPassesItOn() {
        let emptyField = PasteTargetFocus(
            kind: .emptyField(field(value: "", caret: 0)),
            clipboardReadsPerPaste: 2
        )

        XCTAssertFalse(makeCheck(initial: emptyField, reads: .init(byTarget: 1)).didTextArriveAtFocus())
        XCTAssertTrue(makeCheck(initial: emptyField, reads: .init(byTarget: 2)).didTextArriveAtFocus())
    }

    func testReadableEditorThatStaysEmptyTookNothing() {
        let check = makeCheck(initial: textFocus(value: "", caret: 0), reads: .init(byTarget: 1))

        XCTAssertFalse(check.didTextArriveAtFocus())
        XCTAssertTrue(check.rulesOutInsertion(observedAs: .structuralInsertionObserved))
    }

    func testReadableEditorThatFillsInOtherTextTookNothing() {
        let check = makeCheck(
            initial: textFocus(value: "", caret: 0),
            current: textFocus(value: "file content", caret: 0),
            reads: .init(byTarget: 1)
        )

        XCTAssertFalse(check.didTextArriveAtFocus())
        XCTAssertTrue(check.rulesOutInsertion(observedAs: .structuralInsertionObserved))
    }

    func testPageWithFieldsNeedsOneOfThemToGainTheText() {
        let field = field(value: "", caret: 0)
        let initial = PasteTargetFocus(kind: .page(fields: [field]), clipboardReadsPerPaste: 1)
        let filled = PasteTargetFocus(
            kind: .page(fields: [self.field(value: payload, caret: 7)]),
            clipboardReadsPerPaste: 1
        )

        XCTAssertFalse(makeCheck(initial: initial, reads: .init(byTarget: 1)).didTextArriveAtFocus())
        XCTAssertTrue(makeCheck(initial: initial, current: filled, reads: .init(byTarget: 1)).didTextArriveAtFocus())
    }

    func testFieldThatIsOnlyShownAfterThePasteNeedsToHoldTheText() {
        func arrives(value: String) -> Bool {
            makeCheck(
                initial: PasteTargetFocus(kind: .surface, clipboardReadsPerPaste: 1),
                current: PasteTargetFocus(kind: .page(fields: [field(value: value, caret: nil)]), clipboardReadsPerPaste: 1),
                reads: .init(byTarget: 1)
            ).didTextArriveAtFocus()
        }

        XCTAssertTrue(arrives(value: "line " + payload))
        XCTAssertFalse(arrives(value: "line"))
    }

    func testEmptyFieldMayChangeHowItWritesTheTextButNotDropIt() {
        func arrives(value: String) -> Bool {
            makeCheck(
                initial: textFocus(value: "", caret: 0),
                current: textFocus(value: value, caret: 2),
                reads: .init(byTarget: 1)
            ).didTextArriveAtFocus()
        }

        XCTAssertTrue(arrives(value: payload.uppercased()))
        XCTAssertFalse(arrives(value: String(payload.prefix(2))))
    }

    func testSingleLineFieldThatKeepsOnlyAFewCharactersDidNotTakeTheText() {
        func isRuledOut(role: String) -> Bool {
            makeCheck(
                initial: textFocus(value: "1", caret: 1),
                current: textFocus(value: "12", caret: 2),
                session: StubReadSession(reads: .init(byTarget: 1)),
                role: role
            ).rulesOutInsertion(observedAs: .structuralInsertionObserved)
        }

        XCTAssertTrue(isRuledOut(role: "AXTextField"))
        XCTAssertFalse(isRuledOut(role: "AXTextArea"))
    }

    func testReadableTextNeedsOnlyOneReadOfTheClipboard() {
        let field = field(value: "", caret: 0)

        XCTAssertFalse(PasteTargetFocus(kind: .text(field), clipboardReadsPerPaste: 2).needsEveryRead)
        XCTAssertTrue(PasteTargetFocus(kind: .emptyField(field), clipboardReadsPerPaste: 2).needsEveryRead)
        XCTAssertTrue(PasteTargetFocus(kind: .surface, clipboardReadsPerPaste: 2).needsEveryRead)
    }

    func testObservedPayloadStandsAsLongAsAnyoneReadTheText() {
        let initial = textFocus(value: "", caret: 0)
        let current = textFocus(value: payload, caret: 7)

        XCTAssertFalse(
            makeCheck(initial: initial, current: current, reads: .init(byOthers: 1))
                .rulesOutInsertion(observedAs: .expectedPayloadObserved)
        )
        XCTAssertTrue(
            makeCheck(initial: initial, current: current, reads: .init())
                .rulesOutInsertion(observedAs: .expectedPayloadObserved)
        )
    }

    func testFocusThatIsReportedLateIsAwaitedOnceTheTargetReadTheText() {
        let surface = PasteTargetFocus(kind: .surface, clipboardReadsPerPaste: 1)

        func arrives(reads: PasteClipboardReads) -> Bool {
            var focusRequests = 0
            return makeCheck(
                initial: nil,
                currentFocus: {
                    focusRequests += 1
                    return focusRequests > 3 ? surface : nil
                },
                session: StubReadSession(reads: reads),
                focusTimeout: 60
            ).didTextArriveAtFocus()
        }

        XCTAssertTrue(arrives(reads: .init(byTarget: 1)))
        XCTAssertFalse(arrives(reads: .init(byOthers: 1)))
    }

    func testFinishEndsTheReadSession() {
        let session = StubReadSession(reads: .init())
        makeCheck(initial: nil, session: session).finish()

        XCTAssertTrue(session.isFinished)
    }

    private func makeCheck(
        initial: PasteTargetFocus?,
        current: PasteTargetFocus? = nil,
        reads: PasteClipboardReads,
        terminalInput: PasteTerminalInputMonitor? = nil
    ) -> PasteDeliveryCheck {
        makeCheck(
            initial: initial,
            current: current,
            session: StubReadSession(reads: reads),
            terminalInput: terminalInput
        )
    }

    private func makeCheck(
        initial: PasteTargetFocus?,
        current: PasteTargetFocus? = nil,
        currentFocus: (() -> PasteTargetFocus?)? = nil,
        session: StubReadSession,
        terminalInput: PasteTerminalInputMonitor? = nil,
        role: String? = nil,
        focusTimeout: TimeInterval = 0
    ) -> PasteDeliveryCheck {
        PasteDeliveryCheck(
            expectedText: payload,
            insertionComparator: PasteInsertionComparator(axInspector: StubPasteAXInspector(role: role)),
            initialFocus: initial,
            currentFocus: currentFocus ?? { current ?? initial },
            readSession: session,
            terminalInput: terminalInput,
            timeout: 0,
            focusTimeout: focusTimeout,
            pollInterval: 0
        )
    }

    private func textFocus(value: String, caret: Int?) -> PasteTargetFocus {
        PasteTargetFocus(kind: .text(field(value: value, caret: caret)), clipboardReadsPerPaste: 1)
    }

    private func field(value: String, caret: Int?) -> PasteMenuFallbackVerificationSnapshot {
        PasteMenuFallbackVerificationSnapshot(
            element: AXUIElementCreateApplication(ProcessInfo.processInfo.processIdentifier),
            selectedRange: caret.map { CFRange(location: $0, length: 0) },
            valueLength: (value as NSString).length,
            valueText: value
        )
    }
}

private final class StubReadSession: PasteClipboardReadSessioning {
    let reads: PasteClipboardReads
    private(set) var isFinished = false

    init(reads: PasteClipboardReads) {
        self.reads = reads
    }

    func finish() {
        isFinished = true
    }
}

private final class StubTerminalSessionReader: PasteTerminalSessionReading {
    var sentByteCount: Int64 = 0

    func sessionStates() -> [UInt32: PasteTerminalSessionState] { [1: .init(bytesHandledByApp: sentByteCount)] }
    func bytesHandledByApp() -> [UInt32: Int64] { [1: sentByteCount] }
}

private struct StubPasteAXInspector: PasteAXInspecting {
    var role: String?

    func focusedInsertionContext() -> PasteInsertionContext? { nil }
    func focusedUIElement() -> AXUIElement? { nil }
    func roleString(for element: AXUIElement) -> String? { role }
    func selectedRange(for element: AXUIElement) -> CFRange? { nil }
    func stringForRange(_ range: CFRange, element: AXUIElement) -> String? { nil }
    func previousCharacterFromValueAttribute(element: AXUIElement, caretLocation: Int) -> Character? { nil }
    func valueLengthForMenuVerification(element: AXUIElement) -> Int? { nil }
    func valueStringForMenuVerification(element: AXUIElement) -> String? { nil }
    func candidateVerificationElements(
        for pid: pid_t,
        maxDepth: Int,
        maxNodes: Int,
        maxCandidates: Int
    ) -> [AXUIElement] { [] }
}
