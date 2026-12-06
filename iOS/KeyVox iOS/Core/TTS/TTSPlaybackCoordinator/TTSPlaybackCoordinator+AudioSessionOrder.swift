import Foundation

extension TTSPlaybackCoordinator {
    /// Runs `operation` once every audio session operation queued before it has finished, and
    /// holds the next one until it finishes. Activation and deactivation finish on the
    /// session's own time, so running them one at a time in the order they were asked for is
    /// what keeps one from an earlier playback from landing on a newer one.
    @discardableResult
    func enqueueAudioSessionOperation<Outcome: Sendable>(
        _ operation: @escaping @MainActor () async -> Outcome
    ) -> Task<Outcome, Never> {
        let previousOperation = audioSessionOperationTail
        let step = Task { @MainActor in
            await previousOperation?.value
            return await operation()
        }
        audioSessionOperationTail = Task { _ = await step.value }
        return step
    }
}
