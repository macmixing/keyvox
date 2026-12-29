import Foundation
import Testing

/// Waits for scheduled work by the state it leaves, checking until `condition` holds. A wait that
/// succeeds takes only as long as the work does, so the timeout is long enough for a busy machine.
@MainActor
func waitUntil(
    timeout: TimeInterval = 30,
    sourceLocation: SourceLocation = #_sourceLocation,
    condition: @MainActor () -> Bool
) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() >= deadline {
            Issue.record("Timed out waiting for condition.", sourceLocation: sourceLocation)
            return
        }
        try await Task.sleep(for: .milliseconds(10))
    }
}
