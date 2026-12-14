import Foundation

/// The speech engine that produced a transcript. Engines punctuate chunk ends differently, so
/// decisions calibrated per engine look it up by this value.
public enum DictationTranscriptionEngine: String, Sendable, Equatable, CaseIterable {
    case whisper
    case parakeet
}
