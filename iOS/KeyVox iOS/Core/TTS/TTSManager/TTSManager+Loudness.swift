import Foundation

extension TTSManager {
    /// How loud the voice is right now, from 0 to 1, for views that move with it. Read it only
    /// while such a view is on screen: each reading measures the audio at the playback position.
    var currentPlaybackLoudness: Float {
        playbackCoordinator.currentPlaybackLoudness
    }
}
