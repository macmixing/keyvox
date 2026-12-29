import Foundation

extension TTSPlaybackCoordinator {
    /// The synthesis stopped keeping its speed in the background partway, so from here playback
    /// follows the rules of a synthesis that slows there, which have not yet seen it hand off.
    func handleSynthesisLostBackgroundSpeed() {
        guard synthesisKeepsSpeedInBackground else { return }
        synthesisKeepsSpeedInBackground = false
        hasObservedBackgroundSafeCompute = false
        isBackgroundSafeState = false
        notifyBackgroundSafetyChanged()
    }
}
