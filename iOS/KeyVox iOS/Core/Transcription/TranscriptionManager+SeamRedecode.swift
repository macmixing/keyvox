import Foundation
import KeyVoxCore

/// Feeds the recording in progress to the active engine's seam re-decode session.
extension TranscriptionManager {
    func startSeamRedecodes() {
        cancelSeamRedecodes()
        guard let redecoder = transcriptionService as? any DictationSeamRedecoding,
              let session = DictationSeamRedecodeSession(redecoder: redecoder) else { return }
        seamRedecodes = session
        recorder.setFrameSink { session.append($0) }
    }

    /// Stops feeding the session and hands it to transcription. The manager keeps it, so a cancel
    /// still reaches a transcription waiting on its last decode.
    func handOffSeamRedecodes() -> DictationSeamRedecodeSession? {
        recorder.setFrameSink(nil)
        return seamRedecodes
    }

    func cancelSeamRedecodes() {
        handOffSeamRedecodes()?.cancel()
        seamRedecodes = nil
    }
}
