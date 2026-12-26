import Cocoa

protocol PasteDeliveryChecking {
    /// Whether content that cannot be read back took the text.
    func didUnreadableContentTakeText() -> Bool
    /// Whether the text is where the keyboard focus is now.
    func didTextArriveAtFocus() -> Bool
    /// Whether an insertion that seems to have happened cannot have, because the text never got there.
    func rulesOutInsertion(observedAs outcome: PasteMenuFallbackVerificationOutcome) -> Bool
    func finish()
}

/// Decides whether a paste arrived from who read the clipboard and what had the focus.
final class PasteDeliveryCheck: PasteDeliveryChecking {
    private let expectedText: String
    private let insertionComparator: PasteInsertionComparator
    private let initialFocus: PasteTargetFocus?
    private let currentFocus: () -> PasteTargetFocus?
    private let readSession: PasteClipboardReadSessioning
    private let terminalInput: PasteTerminalInputMonitor?
    private let timeout: TimeInterval
    private let focusTimeout: TimeInterval
    private let pollInterval: TimeInterval

    init(
        expectedText: String,
        insertionComparator: PasteInsertionComparator,
        initialFocus: PasteTargetFocus?,
        currentFocus: @escaping () -> PasteTargetFocus?,
        readSession: PasteClipboardReadSessioning,
        terminalInput: PasteTerminalInputMonitor?,
        timeout: TimeInterval,
        focusTimeout: TimeInterval,
        pollInterval: TimeInterval
    ) {
        self.expectedText = expectedText
        self.insertionComparator = insertionComparator
        self.initialFocus = initialFocus
        self.currentFocus = currentFocus
        self.readSession = readSession
        self.terminalInput = terminalInput
        self.timeout = timeout
        self.focusTimeout = focusTimeout
        self.pollInterval = pollInterval
    }

    func didUnreadableContentTakeText() -> Bool {
        guard let initialFocus, case .surface = initialFocus.kind,
              poll({ self.didTargetRead(initialFocus) }),
              // The keyboard may have moved to readable text just before the paste reached the app.
              case .surface = currentFocus()?.kind else { return false }
        return poll(didTerminalPassTextOn)
    }

    func didTextArriveAtFocus() -> Bool {
        let canFocusBecomeClearer = isInitialFocusUnclear && poll { self.readSession.reads.byTarget > 0 }
        return poll(for: canFocusBecomeClearer ? focusTimeout : timeout) {
            guard let focus = self.currentFocus(), self.didTargetRead(focus) else { return false }
            return self.didTextArrive(at: focus)
        }
    }

    func rulesOutInsertion(observedAs outcome: PasteMenuFallbackVerificationOutcome) -> Bool {
        switch outcome {
        case .textTakenByTarget:
            return false
        case .expectedPayloadObserved:
            return !poll { self.readSession.reads != PasteClipboardReads() } || isFocusedTextUnchanged()
        case .none:
            return !poll(didTargetReadAsNeeded)
        case .structuralInsertionObserved:
            switch initialFocus?.kind {
            case .surface:
                return true
            case .text(let initial) where !isStructuralChangeProof(from: initial):
                return true
            default:
                break
            }
            return !poll(didTargetReadAsNeeded) || isFocusedTextUnchanged() || didFocusedFieldDropMostOfText()
        }
    }

    func finish() {
        terminalInput?.finish()
        readSession.finish()
    }

    /// Accessibility that has only just started can report no focus, or a code editor without its text.
    private var isInitialFocusUnclear: Bool {
        guard let initialFocus else { return true }
        if case .text(let initial) = initialFocus.kind { return initial.isEmpty }
        return false
    }

    private func didTextArrive(at focus: PasteTargetFocus) -> Bool {
        switch focus.kind {
        case .surface:
            return didTerminalPassTextOn()
        case .text(let current):
            guard let initial = initialSnapshot(of: current.element) else {
                return insertionComparator.isTextBeforeCaret(expectedText, in: current)
            }
            let outcome = insertionComparator.outcome(from: initial, to: current, expectedText: expectedText)
            return isStructuralChangeProof(from: initial)
                ? outcome.didObserveInsertion
                    && !insertionComparator.didFieldDropMostOfText(expectedText, from: initial, to: current)
                : outcome == .expectedPayloadObserved
                    || insertionComparator.doesFieldHoldWords(of: expectedText, in: current)
        case .emptyField:
            // The field took the text without keeping it, so it went on to content the app draws itself.
            return true
        case .page(let fields):
            return fields.contains { field in
                // Accessibility that started during the paste shows the fields only afterwards.
                guard let initial = initialSnapshot(of: field.element) else {
                    return insertionComparator.doesFieldHoldWords(of: expectedText, in: field)
                }
                return insertionComparator.outcome(
                    from: initial,
                    to: field,
                    expectedText: expectedText
                ) == .expectedPayloadObserved
            }
        }
    }

    private func didTerminalPassTextOn() -> Bool {
        terminalInput?.didSessionReceiveText() ?? true
    }

    private func didTargetReadAsNeeded() -> Bool {
        // Only content that shows no text is told apart by how often the clipboard is read.
        if let initialFocus, case .surface = initialFocus.kind { return didTargetRead(initialFocus) }
        return readSession.reads.byTarget > 0
    }

    /// Readable content that starts out empty may only be filling in what was already there.
    private func isStructuralChangeProof(from initial: PasteMenuFallbackVerificationSnapshot) -> Bool {
        !initial.isEmpty
    }

    /// Text that changes elsewhere in the app says nothing about a paste into readable text that did not.
    private func isFocusedTextUnchanged() -> Bool {
        guard case .text(let initial) = initialFocus?.kind,
              case .text(let current) = currentFocus()?.kind, CFEqual(initial.element, current.element) else {
            return false
        }
        return initial.hasSameState(as: current)
    }

    private func didFocusedFieldDropMostOfText() -> Bool {
        guard case .text(let initial) = initialFocus?.kind,
              case .text(let current) = currentFocus()?.kind, CFEqual(initial.element, current.element) else {
            return false
        }
        return insertionComparator.didFieldDropMostOfText(expectedText, from: initial, to: current)
    }

    private func didTargetRead(_ focus: PasteTargetFocus) -> Bool {
        readSession.reads.byTarget >= focus.clipboardReadsNeeded
    }

    private func initialSnapshot(of element: AXUIElement) -> PasteMenuFallbackVerificationSnapshot? {
        switch initialFocus?.kind {
        case .text(let snapshot), .emptyField(let snapshot):
            return CFEqual(snapshot.element, element) ? snapshot : nil
        case .page(let fields):
            return fields.first { CFEqual($0.element, element) }
        case .surface, nil:
            return nil
        }
    }

    private func poll(for duration: TimeInterval? = nil, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(duration ?? timeout)
        while Date() < deadline {
            if condition() { return true }
            usleep(useconds_t(pollInterval * 1_000_000))
        }
        return condition()
    }
}
