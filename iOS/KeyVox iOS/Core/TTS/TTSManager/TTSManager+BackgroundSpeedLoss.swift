import Foundation
import KeyVoxTTS
import UIKit

extension TTSManager {
    /// The Speak AU's synthesis fell back partway to the app's own runtime, which slows to the
    /// CPU-only models in the background, so playback follows Fast Mode's in-process rules from
    /// here. Already in the background, it hands off the way leaving the app does: playback that
    /// is not safe to leave pauses, and playback that has not started waits for the app.
    /// Returns the compute mode the rest of the request runs in.
    func handleSynthesisLostBackgroundSpeed() -> KeyVoxTTSComputeMode {
        Self.log("Synthesis fell back to the app's runtime partway; following the in-process rules.")
        playbackCoordinator.handleSynthesisLostBackgroundSpeed()
        guard UIApplication.shared.applicationState != .active else { return .foreground }

        hasRequestedFastModeBackgroundContinuation = true
        if hasStartedPlaybackForActiveRequest {
            if playbackCoordinator.canContinueBackgroundPlaybackInFastMode == false,
               playbackCoordinator.canPausePlayback {
                Self.log("Pausing playback: the fallback's queued runway is not background-safe yet.")
                pausePlayback()
            }
        } else {
            endBackgroundTaskIfNeeded()
        }
        return .backgroundSafe
    }
}
