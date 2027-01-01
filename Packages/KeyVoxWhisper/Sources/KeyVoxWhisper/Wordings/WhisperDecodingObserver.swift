import Foundation
@preconcurrency import KeyVoxSpeechRuntime

/// Follows a transcription that other wordings may be compared with later.
///
/// The model only remembers the last stretch of audio it encoded, so it has nothing to compare the
/// segments before that with. whisper.cpp encodes again for audio longer than its window, and for
/// shorter audio when the decoder stops before the end. The new stretch does not always end up with
/// a segment.
final class WhisperDecodingObserver {
    /// The number of segments that were finished before the last stretch.
    private(set) var firstSegment: Int32 = 0
    /// Nil when the decoder may go through the same audio several times.
    let answers: WhisperKeptAnswers?
    private let vocabularySize: Int
    private let encoderCallback: whisper_encoder_begin_callback?
    private let encoderCallbackData: UnsafeMutableRawPointer?
    private let logitsCallback: whisper_logits_filter_callback?
    private let logitsCallbackData: UnsafeMutableRawPointer?

    /// Takes over the callbacks in `params` and passes their calls on. Must outlive the transcription.
    init(observing params: inout whisper_full_params, vocabularySize: Int) {
        self.vocabularySize = vocabularySize
        answers = params.decodesGreedilyOnce ? WhisperKeptAnswers() : nil
        encoderCallback = params.encoder_begin_callback
        encoderCallbackData = params.encoder_begin_callback_user_data
        logitsCallback = params.logits_filter_callback
        logitsCallbackData = params.logits_filter_callback_user_data

        let observer = Unmanaged.passUnretained(self).toOpaque()
        params.encoder_begin_callback_user_data = observer
        params.encoder_begin_callback = { context, state, data in
            guard let data else { return true }
            let observer = Unmanaged<WhisperDecodingObserver>.fromOpaque(data).takeUnretainedValue()
            observer.firstSegment = whisper_full_n_segments_from_state(state)
            observer.answers?.removeAll()
            return observer.encoderCallback?(context, state, observer.encoderCallbackData) ?? true
        }
        guard answers != nil else { return }
        params.logits_filter_callback_user_data = observer
        params.logits_filter_callback = { context, state, tokens, tokenCount, logits, data in
            guard let data else { return }
            let observer = Unmanaged<WhisperDecodingObserver>.fromOpaque(data).takeUnretainedValue()
            observer.logitsCallback?(context, state, tokens, tokenCount, logits, observer.logitsCallbackData)
            guard let logits else { return }
            observer.answers?.keep(
                WhisperLogits(UnsafeBufferPointer(start: logits, count: observer.vocabularySize)),
                at: Int(tokenCount)
            )
        }
    }
}

extension whisper_full_params {
    /// Whether the decoder writes each stretch of audio only once, always with the likeliest token.
    var decodesGreedilyOnce: Bool {
        strategy == WHISPER_SAMPLING_GREEDY && temperature == 0 && temperature_inc == 0
    }
}
