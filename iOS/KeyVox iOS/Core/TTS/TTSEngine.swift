import Foundation
import KeyVoxTTS

protocol TTSEngine {
    var isPreparedForSynthesis: Bool { get }
    /// The synthesis keeps the GPU in the background, so it never slows to the CPU-only models.
    var synthesisKeepsSpeedInBackground: Bool { get }

    func prepareIfNeeded() async throws
    func prewarmVoiceIfNeeded(voiceID: String) async throws
    /// Loads the engine and the voice ahead of a request only where the app keeps none of their
    /// memory, and reports whether it did.
    func prewarmOutsideApp(voiceID: String) async throws -> Bool
    func unloadIfNeeded()
    func requestForegroundSynthesisImmediately()
    func requestBackgroundContinuationImmediately()
    func prepareForForegroundSynthesis() async
    func prepareForBackgroundContinuation() async
    /// `onBackgroundSpeedLost` runs if the stream stops keeping speed in the background partway,
    /// before any of its later audio, and returns the compute mode the rest of it runs in.
    func makeAudioStream(
        for text: String,
        voiceID: String,
        fastModeEnabled: Bool,
        onBackgroundSpeedLost: @escaping @MainActor () -> KeyVoxTTSComputeMode
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error>
}
