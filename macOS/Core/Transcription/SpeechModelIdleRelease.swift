import Foundation

/// Lets the loaded speech models go once dictation has been idle for a while.
/// The next recording loads the active model again while the user speaks.
@MainActor
final class SpeechModelIdleRelease {
    private let isBusy: () -> Bool
    private let release: () -> Void
    private let waitForIdleDelay: () async throws -> Void
    private(set) var countdown: Task<Void, Never>?

    init(
        isBusy: @escaping () -> Bool,
        release: @escaping () -> Void,
        // Time spent asleep does not count, so the model is still loaded right after a wake.
        waitForIdleDelay: @escaping () async throws -> Void = {
            try await Task.sleep(for: .seconds(300), tolerance: .seconds(10), clock: SuspendingClock())
        }
    ) {
        self.isBusy = isBusy
        self.release = release
        self.waitForIdleDelay = waitForIdleDelay
    }

    func restartCountdown() {
        countdown?.cancel()
        countdown = Task { [weak self, waitForIdleDelay] in
            while true {
                try? await waitForIdleDelay()
                guard !Task.isCancelled, let self else { return }
                if !self.isBusy() {
                    self.release()
                    return
                }
            }
        }
    }
}
