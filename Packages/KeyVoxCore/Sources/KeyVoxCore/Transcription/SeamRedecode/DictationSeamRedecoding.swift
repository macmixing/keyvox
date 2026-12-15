import Foundation

/// An engine that re-decodes the audio around a long pause with the model it already holds, to learn
/// whether it still hears a sentence break there once both sides are decoded together.
@MainActor
public protocol DictationSeamRedecoding: AnyObject {
    /// The engine whose model decodes the window, or nil when its model is not installed.
    var seamRedecodeEngine: DictationTranscriptionEngine? { get }

    /// Decodes the window around `pause` in `audio`, 16 kHz mono frames with the pause in local
    /// frame offsets. Returns nil when the model is unavailable.
    func redecodeSeam(_ audio: [Float], pause: Range<Int>) async -> String?
}
