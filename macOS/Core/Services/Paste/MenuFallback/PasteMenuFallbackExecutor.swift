import Cocoa
import Darwin

protocol PasteMenuFallbackExecuting {
    func pasteViaMenuBar() -> PasteMenuFallbackAttemptResult
    func liveVerificationProcessIDsOnMainThread(targetProcessID: pid_t?) -> [pid_t]
    func captureVerificationContext() -> PasteMenuFallbackVerificationContext?
    func verifyInsertion(using context: PasteMenuFallbackVerificationContext?) -> Bool
    func verifyInsertionOutcome(
        using context: PasteMenuFallbackVerificationContext?,
        expectedText: String
    ) -> PasteMenuFallbackVerificationOutcome
    func verifyInsertionOutcomeAfterSkippedWait(expectedText: String) -> PasteMenuFallbackVerificationOutcome
    func captureUndoState() -> PasteMenuFallbackUndoState?
    func verifyInsertionWithoutAXContext(
        initialUndoState: PasteMenuFallbackUndoState?
    ) -> Bool
    func startLiveValueChangeVerificationSessions(
        processIDs: [pid_t]
    ) -> [PasteAXLiveSessioning]
    func hasLiveValueChangeSignal(_ sessions: [PasteAXLiveSessioning]) -> Bool
    func verifyInsertionUsingLiveValueChangeSession(
        _ sessions: [PasteAXLiveSessioning]
    ) -> Bool
    func finishLiveValueChangeVerificationSession(
        _ sessions: [PasteAXLiveSessioning]
    )
    func startDeliveryCheck(
        expectedText: String,
        targetProcessID: pid_t?
    ) -> PasteDeliveryChecking?
}

extension PasteMenuFallbackExecuting {
    func verifyInsertionOutcomeAfterSkippedWait(
        expectedText: String
    ) -> PasteMenuFallbackVerificationOutcome {
        _ = expectedText
        return .none
    }

    func startDeliveryCheck(
        expectedText: String,
        targetProcessID: pid_t?
    ) -> PasteDeliveryChecking? {
        _ = expectedText
        _ = targetProcessID
        return nil
    }

    func hasLiveValueChangeSignal(_ sessions: [PasteAXLiveSessioning]) -> Bool {
        sessions.contains(where: { $0.hasSignal() })
    }
}

final class PasteMenuFallbackExecutor: PasteMenuFallbackExecuting {
    /// What was in front when a full wait for late text elements found none. The same focus
    /// and processes will not gain any from another wait.
    private struct FruitlessWait: Equatable {
        let focusedElement: AXUIElement
        let processIDs: [pid_t]
    }

    /// Chromium-based apps finish starting accessibility two seconds after it is first requested.
    private static let focusTimeout: TimeInterval = 2.5

    private let axInspector: PasteAXInspecting
    private let menuScanner: PasteMenuScanner
    private let focusReader: PasteTargetFocusReading
    private let insertionComparator: PasteInsertionComparator
    private let verificationTimeout: TimeInterval
    private let verificationPollInterval: TimeInterval
    private var fruitlessWait: FruitlessWait?
    private var didSkipWait = false

    init(
        axInspector: PasteAXInspecting,
        verificationTimeout: TimeInterval,
        verificationPollInterval: TimeInterval,
        menuScanner: PasteMenuScanner = PasteMenuScanner(),
        focusReader: PasteTargetFocusReading? = nil
    ) {
        self.axInspector = axInspector
        self.focusReader = focusReader ?? PasteTargetFocusReader(axInspector: axInspector)
        self.insertionComparator = PasteInsertionComparator(axInspector: axInspector)
        self.menuScanner = menuScanner
        self.verificationTimeout = verificationTimeout
        self.verificationPollInterval = verificationPollInterval
    }

    func liveVerificationProcessIDsOnMainThread(targetProcessID: pid_t?) -> [pid_t] {
        if Thread.isMainThread {
            return liveVerificationProcessIDs(targetProcessID: targetProcessID)
        }

        var processIDs: [pid_t] = []
        DispatchQueue.main.sync {
            processIDs = liveVerificationProcessIDs(targetProcessID: targetProcessID)
        }
        return processIDs
    }

    func captureVerificationContext() -> PasteMenuFallbackVerificationContext? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return nil }

        let previousFruitlessWait = fruitlessWait
        fruitlessWait = nil
        didSkipWait = false

        let focusedElement = axInspector.focusedUIElement()
        if let focusedContext = focusedElement.flatMap(focusedVerificationContext) {
            return focusedContext
        }

        let processIDs = verificationProcessIDs(for: frontApp)
        // An app that reports no focus may still be loading, so its wait is never remembered.
        let currentWait = focusedElement.map {
            FruitlessWait(focusedElement: $0, processIDs: processIDs)
        }
        didSkipWait = currentWait != nil && currentWait == previousFruitlessWait
        let search = searchCandidates(
            in: processIDs,
            using: didSkipWait
                ? axInspector.availableCandidateVerificationElements
                : axInspector.candidateVerificationElements
        )
        if !search.foundCandidates {
            fruitlessWait = currentWait
        }
        return search.context
    }

    /// Makes up for a wait that `captureVerificationContext` skipped.
    func verifyInsertionOutcomeAfterSkippedWait(
        expectedText: String
    ) -> PasteMenuFallbackVerificationOutcome {
        guard let context = captureVerificationContextAfterSkippedWait() else { return .none }
        // These text elements appeared after the paste, so the text can already be in them and
        // nothing has to change any more.
        if context.snapshots.contains(where: { insertionComparator.isTextBeforeCaret(expectedText, in: $0) }) {
            return .expectedPayloadObserved
        }
        return verifyInsertionOutcome(using: context, expectedText: expectedText)
    }

    private func captureVerificationContextAfterSkippedWait() -> PasteMenuFallbackVerificationContext? {
        guard didSkipWait, let frontApp = NSWorkspace.shared.frontmostApplication else { return nil }
        didSkipWait = false

        if let focusedContext = axInspector.focusedUIElement().flatMap(focusedVerificationContext) {
            return focusedContext
        }
        return searchCandidates(
            in: verificationProcessIDs(for: frontApp),
            using: axInspector.candidateVerificationElements
        ).context
    }

    func verifyInsertion(using context: PasteMenuFallbackVerificationContext?) -> Bool {
        verifyInsertionOutcome(using: context, expectedText: "").didObserveInsertion
    }

    func verifyInsertionOutcome(
        using context: PasteMenuFallbackVerificationContext?,
        expectedText: String
    ) -> PasteMenuFallbackVerificationOutcome {
        guard let context, !context.snapshots.isEmpty else { return .none }
        let deadline = Date().addingTimeInterval(verificationTimeout)
        var didObserveStructuralInsertion = false

        while Date() < deadline {
            for snapshot in context.snapshots {
                let current = self.snapshot(for: snapshot.element)
                switch insertionComparator.outcome(from: snapshot, to: current, expectedText: expectedText) {
                case .expectedPayloadObserved:
                    return .expectedPayloadObserved
                case .structuralInsertionObserved:
                    didObserveStructuralInsertion = true
                case .none, .textTakenByTarget:
                    continue
                }
            }

            usleep(useconds_t(verificationPollInterval * 1_000_000))
        }

        return didObserveStructuralInsertion ? .structuralInsertionObserved : .none
    }

    func startLiveValueChangeVerificationSessions(
        processIDs: [pid_t]
    ) -> [PasteAXLiveSessioning] {
        processIDs.compactMap { PasteAXLiveSession(processID: $0) }
    }

    func verifyInsertionUsingLiveValueChangeSession(
        _ sessions: [PasteAXLiveSessioning]
    ) -> Bool {
        guard !sessions.isEmpty else { return false }

        let deadline = Date().addingTimeInterval(verificationTimeout)
        while Date() < deadline {
            if sessions.contains(where: { $0.hasSignal() }) {
                return true
            }
            waitForNextVerificationPoll()
        }

        return sessions.contains(where: { $0.hasSignal() })
    }

    func finishLiveValueChangeVerificationSession(
        _ sessions: [PasteAXLiveSessioning]
    ) {
        sessions.forEach { $0.close() }
    }

    func startDeliveryCheck(
        expectedText: String,
        targetProcessID: pid_t?
    ) -> PasteDeliveryChecking? {
        // Reads by this app itself are not told apart, and its own text fields can be read back.
        guard let targetProcessID, targetProcessID != getpid() else { return nil }
        let focus = focusReader.currentFocus(processID: targetProcessID)
        guard let readSession = PasteClipboardReadSession.start(
            text: expectedText,
            targetProcessID: targetProcessID,
            observesEveryRead: focus?.needsEveryRead ?? true
        ) else {
            return nil
        }

        let terminalInput = PasteTerminalSessionReader(processID: targetProcessID).map {
            PasteTerminalInputMonitor(text: expectedText, reader: $0)
        }
        terminalInput?.start()

        return PasteDeliveryCheck(
            expectedText: expectedText,
            insertionComparator: insertionComparator,
            initialFocus: focus,
            currentFocus: { [focusReader] in focusReader.currentFocus(processID: targetProcessID) },
            readSession: readSession,
            terminalInput: terminalInput,
            timeout: verificationTimeout / 2,
            focusTimeout: Self.focusTimeout,
            pollInterval: min(0.01, verificationPollInterval)
        )
    }

    func pasteViaMenuBar() -> PasteMenuFallbackAttemptResult {
        performForFrontApp(pressPasteItem)
    }

    func captureUndoState() -> PasteMenuFallbackUndoState? {
        performForFrontApp(readUndoState)
    }

    // The target may read the clipboard before it answers, and that read is served on the main thread.
    // Only the menu of this app itself has to be used from there.
    private func performForFrontApp<Result>(_ work: () -> Result) -> Result {
        guard !Thread.isMainThread,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid() else { return work() }
        return DispatchQueue.main.sync(execute: work)
    }

    private func pressPasteItem() -> PasteMenuFallbackAttemptResult {
        // 1. Get the frontmost app
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return .unavailable }
        let pid = frontApp.processIdentifier
        let accessibilityApp = AXUIElementCreateApplication(pid)

        // 2. Find the Menu Bar
        var menuBar: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(accessibilityApp, kAXMenuBarAttribute as CFString, &menuBar)

        guard result == .success, menuBar != nil else {
            #if DEBUG
            print("Fallback Failed: Could not find Menu Bar.")
            #endif
            return .unavailable
        }

        let menuBarElement = menuBar as! AXUIElement

        // Find "Paste" in any menu so this remains locale/layout resilient.
        var children: CFTypeRef?
        AXUIElementCopyAttributeValue(menuBarElement, kAXChildrenAttribute as CFString, &children)
        guard let menuItems = children as? [AXUIElement] else { return .unavailable }

        switch menuScanner.findPasteItem(in: menuItems) {
        case .enabled(let pasteItem):
            #if DEBUG
            print("Found 'Paste' menu item. Triggering AXPress...")
            #endif
            let error = AXUIElementPerformAction(pasteItem, kAXPressAction as CFString)
            if error == .success {
                #if DEBUG
                print("Fallback Success: AXPress triggered on Paste menu.")
                #endif
                return .actionSucceeded
            } else {
                #if DEBUG
                print("Fallback Warning: AXPress returned error \(error.rawValue). Verifying resulting text state...")
                #endif
                return .actionErrored
            }
        case .disabled:
            #if DEBUG
            print("Fallback Skipped: 'Paste' menu item is disabled (Context doesn't support pasting).")
            #endif
            return .unavailable
        case .notFound:
            #if DEBUG
            print("Fallback Failed: Could not find 'Paste' menu item in any menu.")
            #endif
            return .unavailable
        }
    }

    private func readUndoState() -> PasteMenuFallbackUndoState? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return nil }
        let pid = frontApp.processIdentifier
        let accessibilityApp = AXUIElementCreateApplication(pid)

        var menuBar: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(accessibilityApp, kAXMenuBarAttribute as CFString, &menuBar)
        guard result == .success, let menuBar else { return nil }
        guard CFGetTypeID(menuBar) == AXUIElementGetTypeID() else { return nil }
        let menuBarElement = unsafeBitCast(menuBar, to: AXUIElement.self)

        var children: CFTypeRef?
        AXUIElementCopyAttributeValue(menuBarElement, kAXChildrenAttribute as CFString, &children)
        guard let menuItems = children as? [AXUIElement] else { return nil }

        if let undoItem = menuScanner.findUndoItem(in: menuItems) {
            return PasteMenuFallbackUndoState(
                title: menuScanner.menuItemTitle(undoItem),
                isEnabled: menuScanner.menuItemEnabled(undoItem)
            )
        }

        return nil
    }

    func verifyInsertionWithoutAXContext(
        initialUndoState: PasteMenuFallbackUndoState?
    ) -> Bool {
        guard let initialUndoState else { return false }

        let deadline = Date().addingTimeInterval(verificationTimeout)
        while Date() < deadline {
            if let currentUndoState = captureUndoState(),
               undoStateChanged(from: initialUndoState, to: currentUndoState) {
                return true
            }

            waitForNextVerificationPoll()
        }

        return false
    }

    private func focusedVerificationContext(
        _ focusedElement: AXUIElement
    ) -> PasteMenuFallbackVerificationContext? {
        let focusedSnapshot = snapshot(for: focusedElement)
        guard focusedSnapshot.hasVerificationSignal else { return nil }
        return PasteMenuFallbackVerificationContext(snapshots: [focusedSnapshot])
    }

    private func searchCandidates(
        in processIDs: [pid_t],
        using findCandidates: (pid_t, Int, Int, Int) -> [AXUIElement]
    ) -> (context: PasteMenuFallbackVerificationContext?, foundCandidates: Bool) {
        var foundCandidates = false

        for processID in processIDs {
            let discovered = findCandidates(processID, 14, 8_000, 16)
            foundCandidates = foundCandidates || !discovered.isEmpty

            var snapshots: [PasteMenuFallbackVerificationSnapshot] = []
            var seen = Set<UInt>()
            for element in discovered {
                let candidateSnapshot = snapshot(for: element)
                guard candidateSnapshot.hasVerificationSignal,
                      seen.insert(elementHash(element)).inserted else { continue }
                snapshots.append(candidateSnapshot)
            }

            if !snapshots.isEmpty {
                return (PasteMenuFallbackVerificationContext(snapshots: snapshots), true)
            }
        }

        return (nil, foundCandidates)
    }

    private func snapshot(for element: AXUIElement) -> PasteMenuFallbackVerificationSnapshot {
        PasteMenuFallbackVerificationSnapshot(
            element: element,
            selectedRange: axInspector.selectedRange(for: element),
            valueLength: axInspector.valueLengthForMenuVerification(element: element),
            valueText: axInspector.valueStringForMenuVerification(element: element)
        )
    }

    private func undoStateChanged(
        from oldState: PasteMenuFallbackUndoState,
        to newState: PasteMenuFallbackUndoState
    ) -> Bool {
        oldState.title != newState.title || oldState.isEnabled != newState.isEnabled
    }

    private func waitForNextVerificationPoll() {
        let interval = max(0.001, verificationPollInterval)
        if Thread.isMainThread {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(interval))
        } else {
            usleep(useconds_t(interval * 1_000_000))
        }
    }

    private func elementHash(_ element: AXUIElement) -> UInt {
        UInt(bitPattern: Unmanaged.passUnretained(element).toOpaque())
    }

    private func liveVerificationProcessIDs(targetProcessID: pid_t?) -> [pid_t] {
        if let frontApp = NSWorkspace.shared.frontmostApplication {
            return verificationProcessIDs(for: frontApp)
        }

        if let targetProcessID {
            return [targetProcessID]
        }

        return []
    }

    private func verificationProcessIDs(for frontApp: NSRunningApplication) -> [pid_t] {
        var processIDs = [frontApp.processIdentifier]
        var seenProcessIDs = Set(processIDs)
        guard let frontBundleURL = frontApp.bundleURL else { return processIDs }

        let frontBundlePath = frontBundleURL.standardizedFileURL.path
        let supportPrefix = frontBundleURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Support", isDirectory: true)
            .standardizedFileURL
            .path + "/"
        let bundlePrefix = frontBundlePath + "/"

        let relatedSupportProcessIDs = NSWorkspace.shared.runningApplications
            .filter { app in
                guard app.processIdentifier != frontApp.processIdentifier,
                      let bundlePath = app.bundleURL?.standardizedFileURL.path else {
                    return false
                }
                return bundlePath.hasPrefix(supportPrefix)
            }
            .map(\.processIdentifier)
            .sorted()

        for processID in relatedSupportProcessIDs
            where seenProcessIDs.insert(processID).inserted && hasAccessibilitySurface(processID: processID) {
            processIDs.append(processID)
        }

        for processID in executableProcessIDs(withPathPrefix: bundlePrefix)
            where seenProcessIDs.insert(processID).inserted && hasAccessibilitySurface(processID: processID) {
            processIDs.append(processID)
        }

        return processIDs
    }

    private func hasAccessibilitySurface(processID: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(processID)
        var focusedWindowRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &focusedWindowRef) == .success,
           focusedWindowRef != nil {
            return true
        }

        var windowsRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &windowsRef) == .success,
           let windows = windowsRef as? [AXUIElement],
           !windows.isEmpty {
            return true
        }

        var childrenRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(app, kAXChildrenAttribute as CFString, &childrenRef) == .success,
           let children = childrenRef as? [AXUIElement],
           !children.isEmpty {
            return true
        }

        return false
    }

    private func executableProcessIDs(withPathPrefix pathPrefix: String) -> [pid_t] {
        let processCount = proc_listallpids(nil, 0)
        guard processCount > 0 else { return [] }

        var processIDs = [pid_t](repeating: 0, count: Int(processCount) + 64)
        let bytes = proc_listallpids(&processIDs, Int32(processIDs.count * MemoryLayout<pid_t>.stride))
        guard bytes > 0 else { return [] }

        let returnedCount = Int(bytes) / MemoryLayout<pid_t>.stride
        return processIDs
            .prefix(returnedCount)
            .filter { processID in
                guard processID > 0,
                      let executablePath = executablePath(for: processID) else {
                    return false
                }
                return executablePath.hasPrefix(pathPrefix)
            }
            .sorted()
    }

    private func executablePath(for processID: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4_096)
        let byteCount = proc_pidpath(processID, &buffer, UInt32(buffer.count))
        guard byteCount > 0 else { return nil }
        return String(cString: buffer)
    }
}
