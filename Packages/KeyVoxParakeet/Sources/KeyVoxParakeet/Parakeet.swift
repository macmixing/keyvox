import Foundation

public final class Parakeet {
    private let runtime: ParakeetRuntime
    public var params: ParakeetParams

    public init(fromModelURL modelURL: URL, withParams params: ParakeetParams = .default) throws {
        self.params = params
        self.runtime = try ParakeetRuntime(modelURL: modelURL)
    }

    public init(
        fromModelURL modelURL: URL,
        withParams params: ParakeetParams = .default,
        backendFactory: ((URL) throws -> (any ParakeetRuntimeBackend)?)?
    ) throws {
        self.params = params
        self.runtime = try ParakeetRuntime(modelURL: modelURL, backendFactory: backendFactory)
    }

    public func transcribe(audioFrames: [Float]) async throws -> [ParakeetSegment] {
        try await transcribeWithMetadata(audioFrames: audioFrames).segments
    }

    public func transcribeWithMetadata(audioFrames: [Float]) async throws -> ParakeetTranscriptionResult {
        try await runtime.transcribe(audioFrames: audioFrames, params: params)
    }

    /// How well other wordings fit the recording of a transcription, in the order they are given.
    ///
    /// Nil for a wording that cannot be compared, and for all of them once the runtime has gone on to
    /// another transcription, was unloaded, or its model cannot tell. Neither changes the
    /// transcription nor the next one. Most wordings are settled by what the model answered during the
    /// transcription. For the others it is asked again, the most promising first, and they are nil once
    /// it was asked `maximumStepCount` times. Comparing stops when the task is cancelled.
    public func fits(
        of wordings: [ParakeetWording],
        in recording: ParakeetRecording,
        maximumStepCount: Int = .max
    ) async -> [ParakeetWordingFit?] {
        await runtime.fits(of: wordings, in: recording, maximumStepCount: maximumStepCount)
    }

    public func cancelCurrentTranscription() {
        runtime.cancelCurrentTranscription()
    }

    public func unload() {
        runtime.unload()
    }
}
