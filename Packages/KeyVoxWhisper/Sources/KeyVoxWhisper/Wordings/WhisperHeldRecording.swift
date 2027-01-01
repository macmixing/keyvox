import Foundation
@preconcurrency import KeyVoxSpeechRuntime

/// What is left of a transcription for comparing other wordings with its audio.
///
/// Used only on the inference queue of its `Whisper`.
final class WhisperHeldRecording: @unchecked Sendable {
    struct Source {
        let context: OpaquePointer
        let languageID: Int32
        let segmentCount: Int32
        /// The first segment of the stretch of audio the model still holds.
        let firstSegment: Int32
        let threadCount: Int32
        let isTranslation: Bool
        let omitsTimestamps: Bool
        /// Whether the decoder can only have gone through the text once, with no other text before it.
        let isSinglePass: Bool

        init(
            context: OpaquePointer,
            languageID: Int32,
            params: whisper_full_params,
            segmentCount: Int32,
            firstSegment: Int32
        ) {
            self.context = context
            self.languageID = languageID
            self.segmentCount = segmentCount
            self.firstSegment = firstSegment
            threadCount = params.n_threads
            isTranslation = params.translate
            omitsTimestamps = params.no_timestamps
            isSinglePass = firstSegment == 0
                && params.decodesGreedilyOnce
                && params.no_context && params.initial_prompt == nil && params.prompt_tokens == nil
        }
    }

    struct Sequence {
        let start: [whisper_token]
        let tokens: [WhisperHeardToken]
        /// Where each token's text begins in the recording's text.
        let offsets: [Int]
    }

    /// Timestamps count in steps of this many hundredths of a second.
    private static let timestampStep: Int64 = 2

    let source: Source
    let answers: WhisperKeptAnswers?
    /// The tokens the decoder went through for the stretch of audio the model still holds. Nil when
    /// the text cannot be followed token by token.
    let sequence: Sequence?
    /// How many tokens of the sequence, its start included, the decoder has in place.
    var decodedCount: Int

    init(source: Source, answers: WhisperKeptAnswers?, textLength: Int, runtime: WhisperTokenRuntime) {
        self.source = source
        self.answers = answers
        sequence = Self.sequence(of: source, textLength: textLength, runtime: runtime)
        decodedCount = source.isSinglePass ? sequence.map { $0.start.count + $0.tokens.count } ?? 0 : 0
    }

    private static func sequence(of source: Source, textLength: Int, runtime: WhisperTokenRuntime) -> Sequence? {
        let segments = runtime.segments(source.context, 0..<source.segmentCount)
        let lengths = segments.map { $0.tokens.reduce(0) { $0 + $1.bytes.count } }
        // Text that is not made of whole characters reads differently than it is decoded.
        guard source.firstSegment < source.segmentCount, lengths.reduce(0, +) == textLength else { return nil }

        let firstTimestamp = runtime.firstTimestamp(source.context)
        var tokens: [WhisperHeardToken] = []
        var previous: WhisperHeardSegment?
        for segment in segments[Int(source.firstSegment)...] {
            if let previous, let end = previous.tokens.last, end.id >= firstTimestamp {
                // Segments leave out the timestamp they start with when another one comes before it.
                let windowStart = previous.endTime - Int64(end.id - firstTimestamp) * timestampStep
                let token = firstTimestamp + whisper_token((segment.startTime - windowStart) / timestampStep)
                tokens.append(WhisperHeardToken(id: token, logProbability: 0, bytes: []))
            }
            tokens += segment.tokens
            previous = segment
        }
        var offsets: [Int] = []
        var offset = lengths[..<Int(source.firstSegment)].reduce(0, +)
        for token in tokens {
            offsets.append(offset)
            offset += token.bytes.count
        }
        return Sequence(start: runtime.startTokens(source), tokens: tokens, offsets: offsets)
    }
}
