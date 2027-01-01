#if canImport(CoreML)
import Foundation

/// What is left of a transcription for comparing other wordings with its audio. Only the handle of
/// the recording keeps it, so it is freed once nobody compares any more.
final class ParakeetCoreMLRecording: @unchecked Sendable {
    /// A token as it was written.
    struct Step {
        let tokenID: Int32
        let frame: Int
        let duration: Int
        /// The decoder right before it, and what the model said from there, frame by frame up to its own.
        let decoderStep: ParakeetCoreMLBackend.DecoderStep
        let predictions: [(frame: Int, prediction: ParakeetWordingSearch.Prediction)]

        /// How likely the model was to wait for the token and write it.
        func logProbability(blankToken: Int32) -> Float {
            logProbabilities(of: tokenID, blankToken: blankToken).last ?? 0
        }

        /// How likely another token was in its place, wherever it fits best.
        func likeliestLogProbability(of token: Int32, blankToken: Int32) -> Float {
            logProbabilities(of: token, blankToken: blankToken).max() ?? 0
        }

        private func logProbabilities(of token: Int32, blankToken: Int32) -> [Float] {
            var waited: Float = 0
            return predictions.map { _, prediction in
                defer { waited += prediction.logProbability(of: blankToken) }
                return waited + prediction.logProbability(of: token)
            }
        }
    }

    /// A stretch of audio that was encoded in one go.
    struct Window {
        let encoderFrames: ParakeetCoreMLBackend.EncoderFrameAccessor
        let steps: [Step]
        /// How often the model was asked to write them.
        let modelStepCount: Int
    }

    /// A token of the whole text, with where its text begins in it.
    struct Token {
        let origin: ParakeetCoreMLBackend.TokenOrigin
        let text: String
        let offset: Int
    }

    let windows: [Window]
    let tokens: [Token]

    init(windows: [Window], tokens origins: [(origin: ParakeetCoreMLBackend.TokenOrigin, text: String)]) {
        self.windows = windows
        var tokens: [Token] = []
        var offset = 0
        for (origin, text) in origins {
            tokens.append(Token(origin: origin, text: text, offset: offset))
            offset += text.utf8.count
        }
        self.tokens = tokens
    }
}
#endif
