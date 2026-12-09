import Foundation
import Network

/// Reports when the network becomes reachable or unreachable, on the queue it is given. It never
/// waits for the network, so starting it never blocks.
final class NetworkPathWatcher: @unchecked Sendable {
    private let monitor = NWPathMonitor()
    private let queue: DispatchQueue
    /// Read and written only on `queue`.
    private var isReachable: Bool?

    init(queue: DispatchQueue) {
        self.queue = queue
    }

    deinit {
        monitor.cancel()
    }

    /// Calls `onChange` on the watcher's queue with the first reachability it sees, then each time
    /// it flips.
    func start(onChange: @escaping @Sendable (Bool) -> Void) {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let reachable = path.status == .satisfied
            guard reachable != self.isReachable else { return }
            self.isReachable = reachable
            onChange(reachable)
        }
        monitor.start(queue: queue)
    }
}
