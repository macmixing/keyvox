import KeyVoxSpeechRuntime

/// The tokens the decoder came close to writing at each step of a transcription, which tells most
/// other wordings apart without asking it again.
///
/// Written while the model transcribes, and only read after that.
final class WhisperKeptAnswers {
    private enum Constants {
        /// How far behind the likeliest token another one is still kept, from the most on. Less is
        /// kept where too many tokens are about as likely.
        static let distances: [Float] = [16, 12, 9, 6]
        static let maximumTokenCountPerStep = 1_024
    }

    enum Answer {
        case exact(Float)
        /// For a token that was not kept.
        case atMost(Float)
    }

    private struct Step {
        let tokens: Range<Int>
        /// The logit that every missing token is below.
        let floor: Float
    }

    private var steps: [Step] = []
    private var tokens: [whisper_token] = []
    private var logits: [Float] = []

    /// Forgets everything, since the decoder starts again on other audio.
    func removeAll() {
        steps.removeAll(keepingCapacity: true)
        tokens.removeAll(keepingCapacity: true)
        logits.removeAll(keepingCapacity: true)
    }

    /// Keeps the answer behind `position` tokens, in place of any from there on.
    func keep(_ answer: WhisperLogits, at position: Int) {
        guard position <= steps.count else { return }
        let start = position < steps.count ? steps[position].tokens.lowerBound : tokens.count
        steps.removeSubrange(position...)
        tokens.removeSubrange(start...)
        logits.removeSubrange(start...)

        let largest = answer.largest
        let floor = Constants.distances.lazy.map { largest - $0 }
            .first { answer.count(above: $0) <= Constants.maximumTokenCountPerStep }
        if let floor {
            answer.forEach(above: floor) { token, logit in
                tokens.append(whisper_token(token))
                logits.append(logit)
            }
        }
        steps.append(Step(tokens: start..<tokens.count, floor: floor ?? .infinity))
    }

    /// How likely `token` was behind `position` tokens, where the decoder wrote `written`. Nil when
    /// nothing tells.
    func logProbability(of token: whisper_token, at position: Int, written: WhisperHeardToken) -> Answer? {
        guard token != written.id else { return .exact(written.logProbability) }
        guard position < steps.count, let writtenLogit = logit(of: written.id, in: steps[position]) else { return nil }
        let known = logit(of: token, in: steps[position])
        let logProbability = (known ?? steps[position].floor) - writtenLogit + written.logProbability
        return known == nil ? .atMost(logProbability) : .exact(logProbability)
    }

    private func logit(of token: whisper_token, in step: Step) -> Float? {
        tokens[step.tokens].firstIndex(of: token).map { logits[$0] }
    }
}
