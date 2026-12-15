import Foundation

extension SwitchableDictationProvider: DictationSeamRedecoding {
    /// The active engine, when it can re-decode seams.
    public var seamRedecodeEngine: DictationTranscriptionEngine? {
        activeSeamRedecoder?.seamRedecodeEngine
    }

    public func redecodeSeam(_ audio: [Float], pause: Range<Int>) async -> String? {
        await activeSeamRedecoder?.redecodeSeam(audio, pause: pause)
    }
}
