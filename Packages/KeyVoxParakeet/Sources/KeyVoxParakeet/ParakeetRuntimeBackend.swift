import Foundation

/// Speech inference supplied by a platform model runtime.
/// Implementations must allow cancellation and unloading while inference is active.
public protocol ParakeetRuntimeBackend: AnyObject {
    func transcribe(audioFrames: [Float], params: ParakeetParams) async throws -> ParakeetTranscriptionResult
    /// How well other wordings fit the recording of the last transcription, in the order they are
    /// given. Nil for a wording that cannot be compared, and for those left when the model was asked
    /// `maximumStepCount` times. Never changes a transcription, and stops when another one starts.
    func fits(
        of wordings: [ParakeetWording],
        in recording: ParakeetRecording,
        maximumStepCount: Int
    ) async -> [ParakeetWordingFit?]
    func cancelCurrentTranscription()
    func unload()
}

public extension ParakeetRuntimeBackend {
    /// For a runtime that cannot tell how likely other wordings are.
    func fits(
        of wordings: [ParakeetWording],
        in recording: ParakeetRecording,
        maximumStepCount: Int
    ) async -> [ParakeetWordingFit?] {
        wordings.map { _ in nil }
    }
}
