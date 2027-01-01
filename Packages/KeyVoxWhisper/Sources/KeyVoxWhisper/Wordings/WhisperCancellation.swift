import Foundation

/// Tells work on the inference queue that nobody waits for it any more.
final class WhisperCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var wasCancelled = false

    var isCancelled: Bool { lock.withLock { wasCancelled } }

    func cancel() {
        lock.withLock { wasCancelled = true }
    }
}
