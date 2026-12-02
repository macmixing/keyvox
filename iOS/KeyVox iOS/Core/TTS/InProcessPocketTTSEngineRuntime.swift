import Foundation
import KeyVoxLinguistics
import KeyVoxTTS

/// Runs PocketTTS in the app's own process, with the CPU-only model set for the background. It
/// never keeps speed in the background, so it has none to lose partway.
final class InProcessPocketTTSEngineRuntime: PocketTTSEngineRuntime {
    private let runtime: KeyVoxPocketTTSRuntime

    var synthesisKeepsSpeedInBackground: Bool { false }

    init(assetLayout: KeyVoxTTSAssetLayout, linguisticAnalyzer: any LinguisticAnalyzing) {
        self.runtime = KeyVoxPocketTTSRuntime(
            assetLayout: assetLayout,
            linguisticAnalyzer: linguisticAnalyzer
        )
    }

    func prepareIfNeeded() async throws {
        try await runtime.prepareIfNeeded()
    }

    func prepareVoiceIfNeeded(_ voice: KeyVoxTTSVoice) async throws {
        try await runtime.prepareVoiceIfNeeded(voice)
    }

    func prewarmOutsideApp(_ voice: KeyVoxTTSVoice) async -> Bool {
        false
    }

    func setPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) async {
        await runtime.setPreferredComputeMode(mode)
    }

    func requestPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) {
        runtime.requestPreferredComputeMode(mode)
    }

    func synthesizeStreaming(
        text: String,
        voice: KeyVoxTTSVoice,
        fastModeEnabled: Bool,
        startingChunkIndex: Int,
        onBackgroundSpeedLost: @escaping @MainActor () -> KeyVoxTTSComputeMode
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        try await runtime.synthesizeStreaming(
            text: text,
            voice: voice,
            fastModeEnabled: fastModeEnabled,
            startingChunkIndex: startingChunkIndex
        )
    }
}
