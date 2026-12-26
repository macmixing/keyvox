import Cocoa

struct PasteClipboardReads: Equatable {
    var byTarget = 0
    var byOthers = 0
}

protocol PasteClipboardReadSessioning {
    var reads: PasteClipboardReads { get }
    func finish()
}

/// Watches who reads the dictated text while it is being pasted.
///
/// The text already on the clipboard is offered again as a promise, which keeps its content,
/// types, and change count. macOS then calls back whenever an app asks for it.
final class PasteClipboardReadSession: NSObject, NSPasteboardTypeOwner, PasteClipboardReadSessioning {
    private static let unansweredProbeDelay: TimeInterval = 0.02
    private static let targetWaitLimit: TimeInterval = 0.15

    private let pasteboard: NSPasteboard
    private let text: String
    private let isTargetWaiting: (TimeInterval) -> Bool
    private let observesEveryRead: Bool
    private let changeCount: Int
    private let lock = NSLock()
    private var recordedReads = PasteClipboardReads()
    private var isFinished = false

    /// `observesEveryRead` offers the text again after each read. A read that arrives in that very
    /// moment can find nothing, so it is reserved for targets that need more than one read counted.
    static func start(
        text: String,
        targetProcessID: pid_t,
        observesEveryRead: Bool,
        pasteboard: NSPasteboard = .general
    ) -> PasteClipboardReadSession? {
        // Reads are served on the main thread, so the paste must be driven from another one.
        guard !Thread.isMainThread else { return nil }
        return DispatchQueue.main.sync {
            PasteClipboardReadSession(
                text: text,
                observesEveryRead: observesEveryRead,
                pasteboard: pasteboard,
                isTargetWaiting: { !respondsToAccessibility(processID: targetProcessID, within: $0) }
            )
        }
    }

    init?(
        text: String,
        observesEveryRead: Bool,
        pasteboard: NSPasteboard,
        isTargetWaiting: @escaping (TimeInterval) -> Bool
    ) {
        guard pasteboard.string(forType: .string) == text else { return nil }
        self.text = text
        self.observesEveryRead = observesEveryRead
        self.pasteboard = pasteboard
        self.isTargetWaiting = isTargetWaiting
        changeCount = pasteboard.changeCount
        super.init()
        guard offerText() else { return nil }
    }

    var reads: PasteClipboardReads {
        lock.withLock { recordedReads }
    }

    /// Puts the plain text back so nothing on the clipboard depends on this session any more.
    func finish() {
        guard Thread.isMainThread else {
            DispatchQueue.main.sync { finish() }
            return
        }
        guard !isFinished else { return }
        isFinished = true
        guard pasteboard.changeCount == changeCount else { return }
        pasteboard.setString(text, forType: .string)
    }

    func pasteboard(_ sender: NSPasteboard, provideDataForType type: NSPasteboard.PasteboardType) {
        let isReadByTarget = waitForTargetToAsk()
        sender.setString(text, forType: type)
        lock.withLock {
            if isReadByTarget {
                recordedReads.byTarget += 1
            } else {
                recordedReads.byOthers += 1
            }
        }

        guard observesEveryRead, !isFinished else { return }
        // Offering again before this call returns would leave the current reader without the text, and
        // work already waiting on the main queue would let the next read slip by unseen.
        let runLoop = CFRunLoopGetMain()
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) {
            guard !self.isFinished, self.pasteboard.changeCount == self.changeCount else { return }
            _ = self.offerText()
        }
        CFRunLoopWakeUp(runLoop)
    }

    private func offerText() -> Bool {
        pasteboard.addTypes([.string], owner: self) == changeCount
    }

    /// An app that waits for this text cannot answer anything else until it is delivered.
    /// A clipboard manager may ask first, so the target gets a moment to ask as well.
    private func waitForTargetToAsk() -> Bool {
        let deadline = Date().addingTimeInterval(Self.targetWaitLimit)
        repeat {
            if isTargetWaiting(Self.unansweredProbeDelay) { return true }
            usleep(1_000)
        } while Date() < deadline
        return false
    }

    private static func respondsToAccessibility(processID: pid_t, within timeout: TimeInterval) -> Bool {
        let answered = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInteractive).async {
            let app = AXUIElementCreateApplication(processID)
            var role: CFTypeRef?
            _ = AXUIElementCopyAttributeValue(app, kAXRoleAttribute as CFString, &role)
            answered.signal()
        }
        return answered.wait(timeout: .now() + timeout) == .success
    }
}
