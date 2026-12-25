import XCTest
@testable import KeyVox

@MainActor
final class PasteCompositionContextReaderTests: XCTestCase {
    func testOneCompositionReadsACompleteContextOnce() {
        let source = StubFocusedContextReader(contexts: [context(caret: 5), context(caret: 9)])
        let reader = PasteCompositionContextReader(axInspector: source)

        reader.beginComposition()
        XCTAssertEqual(reader.focusedInsertionContext()?.caretLocation, 5)
        XCTAssertEqual(reader.focusedInsertionContext()?.caretLocation, 5)
        XCTAssertEqual(source.readCount, 1)
    }

    func testNextCompositionReadsTheTargetAgain() {
        let source = StubFocusedContextReader(contexts: [context(caret: 5), context(caret: 9), context(caret: 12)])
        let reader = PasteCompositionContextReader(axInspector: source)

        reader.beginComposition()
        _ = reader.focusedInsertionContext()
        reader.endComposition()
        XCTAssertEqual(reader.focusedInsertionContext()?.caretLocation, 9)

        reader.beginComposition()
        XCTAssertEqual(reader.focusedInsertionContext()?.caretLocation, 12)
    }

    func testMissingOrIncompleteContextIsReadAgain() {
        let incompleteContexts: [PasteInsertionContext?] = [
            nil,
            PasteInsertionContext(selectionLength: nil, caretLocation: nil, previousCharacter: nil),
            PasteInsertionContext(selectionLength: 0, caretLocation: 5, previousCharacter: nil),
            PasteInsertionContext(selectionLength: 2, caretLocation: 5, precedingText: "words", previousCharacter: "s"),
        ]
        for incompleteContext in incompleteContexts {
            let source = StubFocusedContextReader(contexts: [incompleteContext, context(caret: 5)])
            let reader = PasteCompositionContextReader(axInspector: source)

            reader.beginComposition()
            _ = reader.focusedInsertionContext()
            XCTAssertEqual(reader.focusedInsertionContext()?.previousCharacter, "s")
            XCTAssertEqual(source.readCount, 2)
        }
    }

    private func context(caret: Int) -> PasteInsertionContext {
        PasteInsertionContext(
            selectionLength: 0,
            caretLocation: caret,
            precedingText: "words",
            previousCharacter: "s"
        )
    }
}

private final class StubFocusedContextReader: PasteFocusedContextReading {
    private var contexts: [PasteInsertionContext?]
    private(set) var readCount = 0

    init(contexts: [PasteInsertionContext?]) {
        self.contexts = contexts
    }

    func focusedInsertionContext() -> PasteInsertionContext? {
        readCount += 1
        return contexts.removeFirst()
    }
}
