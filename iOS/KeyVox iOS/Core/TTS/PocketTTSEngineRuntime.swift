import Foundation
import KeyVoxTTS

/// The synthesis behind `PocketTTSEngine`: the in-process runtime, or the Speak AU extension
/// with the in-process runtime as its fallback.
protocol PocketTTSEngineRuntime: AnyObject {
    /// The synthesis keeps the GPU in the background, so it never slows to the CPU-only models.
    var synthesisKeepsSpeedInBackground: Bool { get }
    /// This runtime gave up on the synthesis it prefers and stays on its fallback. A new runtime
    /// tries the preferred synthesis again.
    var hasFallenBack: Bool { get }

    func prepareIfNeeded() async throws
    func prepareVoiceIfNeeded(_ voice: KeyVoxTTSVoice) async throws
    /// Loads the engine and `voice` ahead of a request when this runtime keeps them outside the
    /// app's memory, and reports whether it did. A runtime in the app's own process loads nothing.
    func prewarmOutsideApp(_ voice: KeyVoxTTSVoice) async -> Bool
    func setPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) async
    func requestPreferredComputeMode(_ mode: KeyVoxTTSComputeMode)
    /// `onBackgroundSpeedLost` runs if the request stops keeping speed in the background partway,
    /// before any of its later audio, and returns the compute mode the rest of it runs in.
    func synthesizeStreaming(
        text: String,
        voice: KeyVoxTTSVoice,
        startingChunkIndex: Int,
        onBackgroundSpeedLost: @escaping @MainActor () -> KeyVoxTTSComputeMode
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error>
}

extension PocketTTSEngineRuntime {
    var hasFallenBack: Bool { false }
}
