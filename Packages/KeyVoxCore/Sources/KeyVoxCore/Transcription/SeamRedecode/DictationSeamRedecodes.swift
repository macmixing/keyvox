import Foundation

/// Text an engine decoded around one long pause while the user was still talking.
public struct DictationSeamRedecode: Sendable, Equatable {
    /// The silent run in recording frames.
    public let pause: Range<Int>
    public let text: String

    public init(pause: Range<Int>, text: String) {
        self.pause = pause
        self.text = text
    }
}

/// The seam re-decodes of one dictation, looked up by the chunk boundaries transcription chose.
public struct DictationSeamRedecodes: Sendable, Equatable {
    public let engine: DictationTranscriptionEngine
    public let redecodes: [DictationSeamRedecode]

    public init(engine: DictationTranscriptionEngine, redecodes: [DictationSeamRedecode]) {
        self.engine = engine
        self.redecodes = redecodes
    }

    /// For each chunk join boundary frame, the text decoded around the pause that holds it. Empty when
    /// no decode finished or another engine transcribed the dictation, since then the decodes say
    /// nothing about its text.
    public func texts(atBoundaryFrames frames: [Int], engine resultEngine: DictationTranscriptionEngine?) -> [String?] {
        guard resultEngine == engine, !redecodes.isEmpty else { return [] }
        return frames.map { frame in redecodes.first { $0.pause.contains(frame) }?.text }
    }
}
