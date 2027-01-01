#if canImport(CoreML)
import Foundation

/// What is left of a transcription for comparing other wordings with its audio.
final class ParakeetCoreMLRecording: @unchecked Sendable {
    /// A token as it was written.
    struct Step {
        let tokenID: Int32
        let frame: Int
        let duration: Int
        /// The decoder right before it, and what the model said from there by frame.
        let decoderStep: ParakeetCoreMLBackend.DecoderStep
        let predictions: [Int: ParakeetWordingSearch.Prediction]
    }

    /// A stretch of audio that was encoded in one go.
    struct Window {
        let encoderFrames: ParakeetCoreMLBackend.EncoderFrameAccessor
        let steps: [Step]
    }

    /// A token of the whole text, with where its text begins in it.
    struct Token {
        let origin: ParakeetCoreMLBackend.TokenOrigin
        let text: String
        let offset: Int
    }

    let handle: ParakeetRecording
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
        handle = ParakeetRecording(text: origins.map(\.text).joined())
    }
}
#endif
