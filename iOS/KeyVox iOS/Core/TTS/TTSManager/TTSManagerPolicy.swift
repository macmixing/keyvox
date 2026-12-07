import Foundation

enum TTSManagerPolicy {
    static let continuationGracePeriodNanoseconds: UInt64 = 12_000_000_000

    static func shouldPreventIdleSleep(for state: KeyVoxTTSState, isPlaybackPaused: Bool) -> Bool {
        switch state {
        case .preparing, .generating:
            return true
        case .playing:
            return isPlaybackPaused == false
        case .idle, .finished, .error:
            return false
        }
    }

    static func isActive(_ state: KeyVoxTTSState) -> Bool {
        switch state {
        case .preparing, .generating, .playing:
            return true
        case .idle, .finished, .error:
            return false
        }
    }

    /// Saved audio can be shared while it belongs to the Speak on show: either nothing is active,
    /// or the active request is the one the audio was saved from. While a new Speak is still being
    /// generated, the audio saved from the one before it is not the one on show.
    static func canShareSavedPlayback(
        hasReplayablePlayback: Bool,
        activeRequestID: UUID?,
        savedRequestID: UUID?
    ) -> Bool {
        guard hasReplayablePlayback, let savedRequestID else { return false }
        return activeRequestID == nil || activeRequestID == savedRequestID
    }
}
