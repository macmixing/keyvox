import Foundation
import Testing
@testable import KeyVox_iOS

struct TTSManagerPolicyTests {
    @Test func idleSleepPreventionMatchesPlaybackState() {
        #expect(TTSManagerPolicy.shouldPreventIdleSleep(for: .preparing, isPlaybackPaused: false))
        #expect(TTSManagerPolicy.shouldPreventIdleSleep(for: .generating, isPlaybackPaused: false))
        #expect(TTSManagerPolicy.shouldPreventIdleSleep(for: .playing, isPlaybackPaused: false))
        #expect(TTSManagerPolicy.shouldPreventIdleSleep(for: .playing, isPlaybackPaused: true) == false)
        #expect(TTSManagerPolicy.shouldPreventIdleSleep(for: .idle, isPlaybackPaused: false) == false)
        #expect(TTSManagerPolicy.shouldPreventIdleSleep(for: .finished, isPlaybackPaused: false) == false)
        #expect(TTSManagerPolicy.shouldPreventIdleSleep(for: .error, isPlaybackPaused: false) == false)
    }

    @Test func activeStateMatchesTtsLifecycle() {
        #expect(TTSManagerPolicy.isActive(.preparing))
        #expect(TTSManagerPolicy.isActive(.generating))
        #expect(TTSManagerPolicy.isActive(.playing))
        #expect(TTSManagerPolicy.isActive(.idle) == false)
        #expect(TTSManagerPolicy.isActive(.finished) == false)
        #expect(TTSManagerPolicy.isActive(.error) == false)
    }

    @Test func savedPlaybackIsShareableOnlyForTheSpeakOnShow() {
        let savedRequestID = UUID()

        #expect(
            TTSManagerPolicy.canShareSavedPlayback(
                hasReplayablePlayback: true,
                activeRequestID: nil,
                savedRequestID: savedRequestID
            )
        )
        #expect(
            TTSManagerPolicy.canShareSavedPlayback(
                hasReplayablePlayback: true,
                activeRequestID: savedRequestID,
                savedRequestID: savedRequestID
            )
        )
        #expect(
            TTSManagerPolicy.canShareSavedPlayback(
                hasReplayablePlayback: true,
                activeRequestID: UUID(),
                savedRequestID: savedRequestID
            ) == false
        )
        #expect(
            TTSManagerPolicy.canShareSavedPlayback(
                hasReplayablePlayback: false,
                activeRequestID: nil,
                savedRequestID: savedRequestID
            ) == false
        )
        #expect(
            TTSManagerPolicy.canShareSavedPlayback(
                hasReplayablePlayback: true,
                activeRequestID: nil,
                savedRequestID: nil
            ) == false
        )
    }
}
