import Foundation
import KeyVoxSpeechRuntime

/// Compares wordings with the audio the model still holds from its last transcription.
///
/// What the decoder answered during the transcription rules most wordings out. For the others it
/// carries on from the words before them, the most promising ones, until its steps are used up.
/// It goes through those from the last to the first, since comparing one makes the decoder forget all
/// the words behind it, and going through those again takes longer than the comparison.
///
/// Used only on the inference queue of its `Whisper`.
final class WhisperWordingScorer: @unchecked Sendable {
    private enum Constants {
        /// How many heard tokens behind a wording count too, since they tell whether it ends in the
        /// right place.
        static let followingTokenCount = 1
        /// The runtime keeps the logits of a whole call, so long texts are decoded in small pieces.
        static let maximumBatchSize = 8
        /// How many more tokens in a call take as long as another call.
        static let tokensPerFurtherStep = 4
    }

    /// A wording in the tokens it is decoded with.
    private struct Work {
        let index: Int
        let range: Range<Int>
        let firstToken: Int
        let tokens: [whisper_token]
        let wordingTokenCount: Int
        /// Of the words heard with the token behind them, and of an average token of the words alone.
        let heardLogProbability: Float
        let averageHeardLogProbability: Float
        let minimumLogProbability: Float
        /// What speaks for the wording besides the recording.
        let advantage: Float
        /// How many of the tokens are accounted for, and how likely those are together.
        var knownCount = 0
        var logProbability: Float = 0
        /// The most the whole wording can still reach.
        var promise: Float = 0
        /// How much speaks for another wording for some of the same words already.
        var rivalSupport: Float?

        /// Where the next token that is not accounted for would be.
        var nextPosition: Int { firstToken + knownCount }
        var lead: Float { promise - minimumLogProbability }
        /// How much speaks for the wording altogether, against the words heard.
        var support: Float { promise - heardLogProbability + advantage }
        var isLikelyEnough: Bool { promise >= minimumLogProbability }
        var isFinished: Bool { knownCount == tokens.count }
        var isBehindRival: Bool { rivalSupport.map { support < $0 } ?? false }

        /// Accounts for the next token.
        mutating func add(_ logProbability: Float) {
            self.logProbability += logProbability
            promise = self.logProbability
            knownCount += 1
        }

        var fit: WhisperWordingFit {
            WhisperWordingFit(
                difference: isLikelyEnough ? logProbability - heardLogProbability : nil,
                heardLogProbability: averageHeardLogProbability,
                tokenCount: wordingTokenCount
            )
        }
    }

    private let runtime: WhisperTokenRuntime
    /// Made when it is first needed, since most transcriptions have no other wording to compare.
    private var wordPieces: WhisperWordPieces?
    /// The recording the model holds, for as long as somebody has its handle.
    private weak var recording: WhisperHeldRecording?

    init(runtime: WhisperTokenRuntime) {
        self.runtime = runtime
    }

    func hold(_ recording: WhisperHeldRecording?) {
        self.recording = recording
    }

    /// Nil for a wording that cannot be compared, such as one for words the model no longer holds, one
    /// the decoder has no steps left for, or one behind another wording for some of the same words.
    func fits(
        of wordings: [WhisperWording],
        in recording: WhisperHeldRecording,
        maximumStepCount: Int,
        isCancelled: () -> Bool
    ) -> [WhisperWordingFit?] {
        var fits = [WhisperWordingFit?](repeating: nil, count: wordings.count)
        guard recording === self.recording, let sequence = recording.sequence else { return fits }

        var open: [Work] = []
        var likely: [Work] = []
        for (index, wording) in wordings.enumerated() {
            guard var work = work(for: wording, at: index, in: sequence, context: recording.source.context) else { continue }
            accountForKeptAnswers(&work, recording: recording, sequence: sequence)
            if work.isLikelyEnough, !work.isFinished {
                if work.lead >= wording.minimumLead { open.append(work) }
            } else {
                fits[index] = work.fit
                if work.isLikelyEnough { likely.append(work) }
            }
        }
        open.sort { $0.support > $1.support }
        var remainingStepCount = maximumStepCount
        while !open.isEmpty {
            // Some take fewer steps than they might have, which leaves more for the others.
            var chosen = takeAffordable(from: &open, stepCount: remainingStepCount, recording: recording, sequence: sequence)
            // The steps left over can still show that a wording does not fit.
            if chosen.isEmpty { chosen = [open.removeFirst()] }
            chosen.sort { ($0.nextPosition, $0.support) > ($1.nextPosition, $1.support) }
            for var work in chosen {
                guard !isCancelled() else { return fits }
                work.rivalSupport = likely.filter { $0.range.overlaps(work.range) }.map(\.support).max()
                guard !work.isBehindRival else { continue }
                let heardCount = sequence.start.count + work.nextPosition - 1
                guard replayStepCount(from: recording.decodedCount, to: heardCount) < remainingStepCount else { continue }
                guard decode(
                    &work,
                    recording: recording,
                    sequence: sequence,
                    remainingStepCount: &remainingStepCount,
                    isCancelled: isCancelled
                ) else { return fits }
                guard !work.isLikelyEnough || !work.isBehindRival && work.isFinished else { continue }
                fits[work.index] = work.fit
                if work.isLikelyEnough { likely.append(work) }
            }
        }
        return fits
    }

    /// The most promising wordings that `stepCount` is enough for when they are gone through from the
    /// last to the first.
    private func takeAffordable(
        from open: inout [Work],
        stepCount: Int,
        recording: WhisperHeldRecording,
        sequence: WhisperHeldRecording.Sequence
    ) -> [Work] {
        var taken: [Work] = []
        var wordingSteps = 0
        var replaySteps = 0
        open.removeAll { work in
            let heardCount = sequence.start.count + work.nextPosition - 1
            let replay = max(replaySteps, replayStepCount(from: recording.decodedCount, to: heardCount))
            let steps = wordingSteps + work.tokens.count - work.knownCount
            guard steps + replay <= stepCount else { return false }
            wordingSteps = steps
            replaySteps = replay
            taken.append(work)
            return true
        }
        return taken
    }

    private func work(
        for wording: WhisperWording,
        at index: Int,
        in sequence: WhisperHeldRecording.Sequence,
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

        let wordsLogProbability = tokens[first...last].reduce(0) { $0 + $1.logProbability }
        let heardLogProbability = following.reduce(wordsLogProbability) { $0 + $1.logProbability }
        return Work(
            index: index,
            range: range,
            firstToken: first,
            tokens: wordingTokens + following.map(\.id),
            wordingTokenCount: wordingTokens.count,
            heardLogProbability: heardLogProbability,
            averageHeardLogProbability: wordsLogProbability / Float(last - first + 1),
            minimumLogProbability: heardLogProbability + wording.minimumDifference(wordingTokens.count),
            advantage: wording.advantage(wordingTokens.count)
        )
    }

    private func wordPieces(of text: String, context: OpaquePointer) -> [whisper_token] {
        let wordPieces = self.wordPieces ?? WhisperWordPieces(pieces: runtime.textTokens(context))
        self.wordPieces = wordPieces
        return wordPieces.pieces(of: text) ?? runtime.tokenize(context, text)
    }

    /// The decoder answered for a wording already up to the first token that differs from those heard.
    private func accountForKeptAnswers(
        _ work: inout Work,
        recording: WhisperHeldRecording,
        sequence: WhisperHeldRecording.Sequence
    ) {
        guard let answers = recording.answers else { return }
        for token in work.tokens {
            let position = work.firstToken + work.knownCount
            guard position < sequence.tokens.count,
                  let answer = answers.logProbability(of: token, at: position, written: sequence.tokens[position])
            else { return }
            switch answer {
            case .atMost(let logProbability):
                work.promise += logProbability
                return
            case .exact(let logProbability):
                work.add(logProbability)
            }
            guard work.isLikelyEnough, token == sequence.tokens[position].id else { return }
        }
    }

    /// What the decoder has to go through before it can tell the next token of a wording: the heard
    /// tokens it no longer has in place, and the last token that is accounted for.
    private func tokensToNextAnswer(
        of work: Work,
        recording: WhisperHeldRecording,
        sequence: WhisperHeldRecording.Sequence
    ) -> (tokens: [whisper_token], position: Int) {
        let heard = sequence.start + sequence.tokens.map(\.id)
        let last = sequence.start.count + work.firstToken + work.knownCount - 1
        let position = min(recording.decodedCount, last)
        return (heard[position..<last] + [work.knownCount > 0 ? work.tokens[work.knownCount - 1] : heard[last]], position)
    }

    private func replayStepCount(from decodedCount: Int, to heardCount: Int) -> Int {
        stride(from: decodedCount, to: heardCount, by: Constants.maximumBatchSize).reduce(0) {
            $0 + stepCount(forBatchOf: min(Constants.maximumBatchSize, heardCount - $1))
        }
    }

    private func stepCount(forBatchOf tokenCount: Int) -> Int {
        1 + (tokenCount - 1 + Constants.tokensPerFurtherStep - 1) / Constants.tokensPerFurtherStep
    }

    /// Asks the decoder for the rest of a wording. Returns false when it failed or was stopped.
    private func decode(
        _ work: inout Work,
        recording: WhisperHeldRecording,
        sequence: WhisperHeldRecording.Sequence,
        remainingStepCount: inout Int,
        isCancelled: () -> Bool
    ) -> Bool {
        var (tokens, position) = tokensToNextAnswer(of: work, recording: recording, sequence: sequence)
        let heardCount = position + tokens.count - 1
        recording.decodedCount = 0
        while true {
            guard !isCancelled() else { return false }
            let batch = Array(tokens.prefix(Constants.maximumBatchSize))
            guard let logits = runtime.decode(recording.source.context, batch, position, recording.source.threadCount) else {
                return false
            }
            remainingStepCount -= stepCount(forBatchOf: batch.count)
            position += batch.count
            tokens.removeFirst(batch.count)
            guard tokens.isEmpty else { continue }

            let answer = WhisperLogits(UnsafeBufferPointer(start: logits, count: runtime.vocabularySize(recording.source.context)))
            work.add(answer[Int(work.tokens[work.knownCount])] - answer.normalizer)
            // Every further token can only make it less likely.
            guard work.isLikelyEnough, !work.isBehindRival, !work.isFinished, remainingStepCount > 0 else { break }
            tokens = [work.tokens[work.knownCount - 1]]
        }
        recording.decodedCount = heardCount
        return true
    }
}
