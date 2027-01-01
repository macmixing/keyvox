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
    /// transcription nor the next one. Comparing stops when the task is cancelled.
    public func fits(
        of wordings: [ParakeetWording],
        in recording: ParakeetRecording
    ) async -> [ParakeetWordingFit?] {
        await runtime.fits(of: wordings, in: recording)
    }

    public func cancelCurrentTranscription() {
        runtime.cancelCurrentTranscription()
    }

    public func unload() {
        runtime.unload()
    }
}
