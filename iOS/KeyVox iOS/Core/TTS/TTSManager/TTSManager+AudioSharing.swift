import AVFoundation
import Foundation

extension TTSManager {
    /// Whether the Speak on show has all of its audio rendered and saved.
    var hasShareablePlayback: Bool {
        TTSManagerPolicy.canShareSavedPlayback(
            hasReplayablePlayback: hasReplayablePlayback,
            activeRequestID: activeRequest?.id,
            savedRequestID: lastReplayableRequest?.id
        )
    }

    /// The saved audio of the Speak on show; nil until all of it is rendered.
    func shareablePlaybackAudio() -> TTSShareableAudio? {
        guard hasShareablePlayback,
              let request = lastReplayableRequest,
              let samples = playbackCoordinator.replayablePlaybackSamplesSnapshot() else {
            return nil
        }

        return TTSShareableAudio(
            samples: samples,
            sampleRate: playbackCoordinator.playbackFormat.sampleRate,
            voiceName: AppSettingsStore.TTSVoice(rawValue: request.voiceID)?.displayName,
            createdAt: Date(timeIntervalSince1970: request.createdAt)
        )
    }
}
