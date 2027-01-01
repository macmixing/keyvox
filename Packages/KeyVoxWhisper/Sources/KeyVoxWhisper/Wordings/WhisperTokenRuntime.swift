import Foundation
@preconcurrency import KeyVoxSpeechRuntime

/// A token of a finished transcription.
struct WhisperHeardToken {
    let id: whisper_token
    let logProbability: Float
    /// What it is written with, which is nothing for a timestamp.
    let bytes: [UInt8]
}

struct WhisperHeardSegment {
    /// In hundredths of a second.
    let startTime: Int64
    let endTime: Int64
    let tokens: [WhisperHeardToken]
}

/// The native calls that read a finished transcription and carry on from any point of it.
struct WhisperTokenRuntime {
    /// The tokens every transcription starts with.
    var startTokens: (_ source: WhisperWordingScorer.Source) -> [whisper_token]
    var segments: (_ context: OpaquePointer, _ indexes: Range<Int32>) -> [WhisperHeardSegment]
    var firstTimestamp: (_ context: OpaquePointer) -> whisper_token
    var maximumTokenCount: (_ context: OpaquePointer) -> Int
    var vocabularySize: (_ context: OpaquePointer) -> Int
    /// Every token that writes text, with its text.
    var textTokens: (_ context: OpaquePointer) -> [(id: whisper_token, text: String)]
    var tokenize: (_ context: OpaquePointer, _ text: String) -> [whisper_token]
    /// Forgets everything decoded from `position` on and decodes `tokens` there. Returns the logits
    /// of the token behind them, which last until the next call, or nil when decoding fails.
    var decode: (
        _ context: OpaquePointer,
        _ tokens: [whisper_token],
        _ position: Int,
        _ threadCount: Int32
    ) -> UnsafePointer<Float>?

    static let live = WhisperTokenRuntime(
        startTokens: { source in
            let context = source.context
            var tokens = [whisper_token_sot(context)]
            if whisper_is_multilingual(context) != 0 {
                tokens.append(whisper_token_lang(context, source.languageID))
                tokens.append(source.isTranslation ? whisper_token_translate(context) : whisper_token_transcribe(context))
            }
            if source.omitsTimestamps || omitsTimestamps(context) { tokens.append(whisper_token_not(context)) }
            return tokens
        },
        segments: { context, indexes in
            let endOfText = whisper_token_eot(context)
            return indexes.map { segment in
                WhisperHeardSegment(
                    startTime: whisper_full_get_segment_t0(context, segment),
                    endTime: whisper_full_get_segment_t1(context, segment),
                    tokens: (0..<whisper_full_n_tokens(context, segment)).map { index in
                        let token = whisper_full_get_token_data(context, segment, index)
                        let text = token.id < endOfText ? whisper_token_to_str(context, token.id) : nil
                        return WhisperHeardToken(
                            id: token.id,
                            logProbability: token.plog,
                            bytes: text.map { Array(UnsafeRawBufferPointer(start: $0, count: strlen($0))) } ?? []
                        )
                    }
                )
            }
        },
        firstTimestamp: { whisper_token_beg($0) },
        maximumTokenCount: { Int(whisper_n_text_ctx($0)) },
        vocabularySize: { Int(whisper_n_vocab($0)) },
        textTokens: { context in
            (0..<whisper_token_eot(context)).compactMap { id in
                whisper_token_to_str(context, id).flatMap { String(validatingUTF8: $0) }.map { (id, $0) }
            }
        },
        tokenize: { context, text in
            // No token is shorter than a byte.
            var tokens = [whisper_token](repeating: 0, count: text.utf8.count)
            let count = whisper_tokenize(context, text, &tokens, Int32(tokens.count))
            return count > 0 ? Array(tokens.prefix(Int(count))) : []
        },
        decode: { context, tokens, position, threadCount in
            guard whisper_decode(context, tokens, Int32(tokens.count), Int32(position), threadCount) == 0 else {
                return nil
            }
            // There is a row for each of the tokens, and only the last one is filled in.
            return whisper_get_logits(context).map {
                UnsafePointer($0) + (tokens.count - 1) * Int(whisper_n_vocab(context))
            }
        }
    )

    /// whisper.cpp decodes its first distilled models without timestamps, whatever it is asked for.
    private static func omitsTimestamps(_ context: OpaquePointer) -> Bool {
        let distilledLayerCount: Int32 = 2
        let largestVocabulary: Int32 = 51_866
        return whisper_model_n_text_layer(context) == distilledLayerCount
            && whisper_model_n_vocab(context) != largestVocabulary
    }
}
