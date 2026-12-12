import Foundation

/// Runs a store's save once typing pauses: each call restarts the wait, so a run of keystrokes
/// saves once, after the last of them.
final class TypingPauseSave {
    /// How long typing must pause before the save runs.
    static let pause: TimeInterval = 0.5

    private var pendingSave: DispatchWorkItem?

    /// Runs `save` once `pause` has passed with no further call, replacing any save still waiting.
    func schedule(_ save: @escaping () -> Void) {
        pendingSave?.cancel()
        let workItem = DispatchWorkItem(block: save)
        pendingSave = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.pause, execute: workItem)
    }

    /// Drops the save still waiting, for a store saving right away instead.
    func cancel() {
        pendingSave?.cancel()
        pendingSave = nil
    }
}
