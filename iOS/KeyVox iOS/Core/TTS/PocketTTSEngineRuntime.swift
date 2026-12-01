import Foundation
import KeyVoxTTS

/// The synthesis behind `PocketTTSEngine`: the in-process runtime, or the Speak AU extension
/// with the in-process runtime as its fallback.
protocol PocketTTSEngineRuntime: AnyObject {
    /// The synthesis keeps the GPU in the background, so it never slows to the CPU-only models.
    var synthesisKeepsSpeedInBackground: Bool { get }

    func prepareIfNeeded() async throws
    func prepareVoiceIfNeeded(_ voice: KeyVoxTTSVoice) async throws
    func setPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) async
    func requestPreferredComputeMode(_ mode: KeyVoxTTSComputeMode)
    func synthesizeStreaming(
        text: String,
        voice: KeyVoxTTSVoice,
        fastModeEnabled: Bool,
        startingChunkIndex: Int
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error>
}
