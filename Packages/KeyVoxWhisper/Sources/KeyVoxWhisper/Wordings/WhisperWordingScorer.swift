import Foundation
import KeyVoxSpeechRuntime

/// Compares wordings with the audio the model still holds from its last transcription. The decoder
/// carries on from the words before them, so only the words that differ are decoded.
///
/// Used only on the inference queue of its `Whisper`.
final class WhisperWordingScorer: @unchecked Sendable {
    /// What is known about the last transcription before anyone asks for a comparison.
    struct Source {
        let recordingID: UUID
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
            recordingID: UUID,
            context: OpaquePointer,
            languageID: Int32,
            params: whisper_full_params,
            segmentCount: Int32,
            firstSegment: Int32
        ) {
            self.recordingID = recordingID
            self.context = context
            self.languageID = languageID
            self.segmentCount = segmentCount
            self.firstSegment = firstSegment
            threadCount = params.n_threads
            isTranslation = params.translate
            omitsTimestamps = params.no_timestamps
            isSinglePass = firstSegment == 0
                && params.strategy == WHISPER_SAMPLING_GREEDY
                && params.temperature == 0 && params.temperature_inc == 0
                && params.no_context && params.initial_prompt == nil && params.prompt_tokens == nil
        }
    }

    private enum Constants {
        /// How many heard tokens behind a wording count too, since they tell whether it ends in the
        /// right place.
        static let followingTokenCount = 3
        /// The runtime keeps the logits of a whole call, so long texts are decoded in small pieces.
        static let maximumBatchSize = 8
        /// Timestamps count in steps of this many hundredths of a second.
        static let timestampStep: Int64 = 2
        /// Logits this far below the largest one add nothing to the sum.
        static let negligibleLogitDistance: Float = 24
    }

    private struct Sequence {
        let start: [whisper_token]
        let tokens: [WhisperHeardToken]
        /// Where each token's text begins in the recording's text.
        let offsets: [Int]
    }

    /// A wording in the tokens it is decoded with.
    private struct Work {
        let index: Int
        let firstToken: Int
        let tokens: [whisper_token]
        let wordingTokenCount: Int
        /// Without the first heard token, whose logits the wording's first token is read from too.
        let laterHeardLogProbability: Float
        let minimumDifference: Float
    }

    private let runtime: WhisperTokenRuntime
    /// Made when it is first needed, since most transcriptions have no other wording to compare.
    private var wordPieces: WhisperWordPieces?
    private var source: Source?
    private var sequence: Sequence?
    /// How many tokens of the sequence, its start included, the decoder has in place.
    private var decodedCount = 0

    init(runtime: WhisperTokenRuntime) {
        self.runtime = runtime
    }

    func replaceSource(with source: Source?) {
        self.source = source
        sequence = nil
        decodedCount = 0
    }

    /// Nil for a wording that cannot be compared, such as one for words the model no longer holds.
    func fits(
        of wordings: [WhisperWording],
        in recording: WhisperRecording,
        isCancelled: () -> Bool
    ) -> [WhisperWordingFit?] {
        var fits = [WhisperWordingFit?](repeating: nil, count: wordings.count)
        guard let source, source.recordingID == recording.id,
              let sequence = heardSequence(of: source, textLength: recording.text.utf8.count) else { return fits }

        var workByFirstToken: [Int: [Work]] = [:]
        for (index, wording) in wordings.enumerated() {
            guard let work = work(for: wording, at: index, in: sequence, context: source.context) else { continue }
            workByFirstToken[work.firstToken, default: []].append(work)
        }
        // From the end to the start, the tokens before a wording are still decoded as they were heard.
        for (firstToken, works) in workByFirstToken.sorted(by: { $0.key > $1.key }) {
            guard !isCancelled(), let logits = decode(upTo: firstToken, of: sequence, source: source) else { return fits }
            let position = sequence.start.count + firstToken
            let firstLogProbabilities = logProbabilities(
                of: [sequence.tokens[firstToken].id] + works.map { $0.tokens[0] },
                in: logits,
                source: source
            )
            for (work, first) in zip(works, firstLogProbabilities.dropFirst()) {
                guard !isCancelled(), let fit = fit(
                    of: work,
                    startingWith: first,
                    heardLogProbability: firstLogProbabilities[0] + work.laterHeardLogProbability,
                    at: position,
                    source: source,
                    isCancelled: isCancelled
                ) else { return fits }
                fits[work.index] = fit
            }
        }
        return fits
    }

    private func fit(
        of work: Work,
        startingWith first: Float,
        heardLogProbability: Float,
        at position: Int,
        source: Source,
        isCancelled: () -> Bool
    ) -> WhisperWordingFit? {
        let minimumLogProbability = heardLogProbability + work.minimumDifference
        var logProbability = first
        for (offset, token) in work.tokens.dropLast().enumerated() {
            // Every further token can only make it less likely.
            guard logProbability >= minimumLogProbability else { break }
            guard !isCancelled(),
                  let logits = runtime.decode(source.context, [token], position + offset, source.threadCount)
            else { return nil }
            logProbability += logProbabilities(of: [work.tokens[offset + 1]], in: logits, source: source)[0]
        }
        return WhisperWordingFit(
            difference: logProbability >= minimumLogProbability ? logProbability - heardLogProbability : nil,
            tokenCount: work.wordingTokenCount
        )
    }

    private func work(
        for wording: WhisperWording,
        at index: Int,
        in sequence: Sequence,
        context: OpaquePointer
    ) -> Work? {
        let range = wording.range
        let tokens = sequence.tokens
        guard !range.isEmpty,
              let first = tokens.indices.first(where: { sequence.offsets[$0] + tokens[$0].bytes.count > range.lowerBound }),
              let last = tokens.indices.last(where: { !tokens[$0].bytes.isEmpty && sequence.offsets[$0] < range.upperBound }),
              sequence.offsets[first] <= range.lowerBound, last >= first,
              sequence.offsets[last] + tokens[last].bytes.count >= range.upperBound else { return nil }

        // Tokens start with the space before a word, and may hold more than the words in question.
        let before = tokens[first].bytes.prefix(range.lowerBound - sequence.offsets[first])
        let behind = tokens[last].bytes.dropFirst(range.upperBound - sequence.offsets[last])
        guard let text = String(bytes: before + Array(wording.text.utf8) + behind, encoding: .utf8) else { return nil }
        let wordingTokens = wordPieces(of: text, context: context)
        let following = tokens[(last + 1)...].prefix(Constants.followingTokenCount)
        guard !wordingTokens.isEmpty,
              sequence.start.count + first + wordingTokens.count + following.count <= runtime.maximumTokenCount(context)
        else { return nil }

        return Work(
            index: index,
            firstToken: first,
            tokens: wordingTokens + following.map(\.id),
            wordingTokenCount: wordingTokens.count,
            laterHeardLogProbability: (tokens[(first + 1)..<(last + 1)] + following).reduce(0) { $0 + $1.logProbability },
            minimumDifference: wording.minimumDifference(wordingTokens.count)
        )
    }

    private func wordPieces(of text: String, context: OpaquePointer) -> [whisper_token] {
        let wordPieces = self.wordPieces ?? WhisperWordPieces(pieces: runtime.textTokens(context))
        self.wordPieces = wordPieces
        return wordPieces.pieces(of: text) ?? runtime.tokenize(context, text)
    }

    /// Leaves the decoder with the tokens before `firstToken`, and returns the logits of what follows them.
    private func decode(upTo firstToken: Int, of sequence: Sequence, source: Source) -> UnsafePointer<Float>? {
        let tokens = sequence.start + sequence.tokens[..<firstToken].map(\.id)
        // The last one is decoded again for its logits.
        var position = min(decodedCount, tokens.count - 1)
        decodedCount = 0
        var logits: UnsafePointer<Float>?
        while position < tokens.count {
            let batch = Array(tokens[position...].prefix(Constants.maximumBatchSize))
            logits = runtime.decode(source.context, batch, position, source.threadCount)
            guard logits != nil else { return nil }
            position += batch.count
        }
        decodedCount = tokens.count
        return logits
    }

    private func logProbabilities(
        of tokens: [whisper_token],
        in logits: UnsafePointer<Float>,
        source: Source
    ) -> [Float] {
        let logits = UnsafeBufferPointer(start: logits, count: runtime.vocabularySize(source.context))
        var largest = -Float.infinity
        for logit in logits { largest = max(largest, logit) }
        let least = largest - Constants.negligibleLogitDistance
        var sum = 0.0
        for logit in logits where logit > least { sum += exp(Double(logit - largest)) }
        let normalizer = largest + Float(log(sum))
        return tokens.map { logits[Int($0)] - normalizer }
    }

    /// The tokens the decoder went through for the stretch of audio the model still holds.
    private func heardSequence(of source: Source, textLength: Int) -> Sequence? {
        if let sequence { return sequence }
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
                let windowStart = previous.endTime - Int64(end.id - firstTimestamp) * Constants.timestampStep
                let token = firstTimestamp + whisper_token((segment.startTime - windowStart) / Constants.timestampStep)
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
        let sequence = Sequence(
            start: runtime.startTokens(source),
            tokens: tokens,
            offsets: offsets
        )
        self.sequence = sequence
        decodedCount = source.isSinglePass ? sequence.start.count + tokens.count : 0
        return sequence
    }
}
