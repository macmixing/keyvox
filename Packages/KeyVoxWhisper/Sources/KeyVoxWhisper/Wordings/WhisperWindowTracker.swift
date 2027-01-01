import Foundation
@preconcurrency import KeyVoxSpeechRuntime

/// Notes where the last stretch of audio starts that a transcription encodes. The model only
/// remembers that one, so it has nothing to compare the segments before it with.
///
/// whisper.cpp encodes again for audio longer than its window, and for shorter audio when the
/// decoder stops before the end. The new stretch does not always end up with a segment.
final class WhisperWindowTracker {
    /// The number of segments that were finished before the last stretch.
    private(set) var firstSegment: Int32 = 0
    private let callback: whisper_encoder_begin_callback?
    private let callbackData: UnsafeMutableRawPointer?

    /// Takes over the callback in `params` and passes its calls on. Must outlive the transcription.
    init(observing params: inout whisper_full_params) {
        callback = params.encoder_begin_callback
        callbackData = params.encoder_begin_callback_user_data
        params.encoder_begin_callback_user_data = Unmanaged.passUnretained(self).toOpaque()
        params.encoder_begin_callback = { context, state, data in
            guard let data else { return true }
            let tracker = Unmanaged<WhisperWindowTracker>.fromOpaque(data).takeUnretainedValue()
            tracker.firstSegment = whisper_full_n_segments_from_state(state)
            return tracker.callback?(context, state, tracker.callbackData) ?? true
        }
    }
}
