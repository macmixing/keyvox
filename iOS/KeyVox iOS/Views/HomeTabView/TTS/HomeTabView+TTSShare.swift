import SwiftUI

extension HomeTabView {
    /// The share button shows once the Speak on show has all of its audio saved.
    var showsTTSShareButton: Bool {
        ttsManager.hasShareablePlayback
    }

    func handleShareTTSAudioAction() {
        guard let audio = ttsManager.shareablePlaybackAudio() else { return }
        ttsAudioShareController.share(audio, appHaptics: appHaptics)
    }
}
