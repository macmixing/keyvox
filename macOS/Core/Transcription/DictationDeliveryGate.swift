import Foundation

/// Decides whether a dictation may still insert its text. A cancelled dictation can finish its rewrite
/// long after a newer one has started, so every step is tied to the dictation it belongs to.
struct DictationDeliveryGate {
    private var activeID: UUID?
    // A dictation cancelled after its text was handed over for pasting still has to be recorded.
    private var deliveredIDs = Set<UUID>()

    mutating func begin(_ id: UUID) {
        activeID = id
    }

    mutating func cancel() {
        activeID = nil
    }

    func isActive(_ id: UUID) -> Bool {
        activeID == id
    }

    /// Returns whether the text of this dictation may be inserted, and remembers that it was.
    mutating func claimDelivery(_ id: UUID) -> Bool {
        guard isActive(id) else { return false }
        deliveredIDs.insert(id)
        return true
    }

    /// Returns whether the result of a finished dictation counts. Call once per dictation.
    mutating func acceptResult(_ id: UUID) -> Bool {
        deliveredIDs.remove(id) != nil || isActive(id)
    }

    /// Returns whether this dictation was still the active one.
    mutating func end(_ id: UUID) -> Bool {
        guard isActive(id) else { return false }
        activeID = nil
        return true
    }
}
