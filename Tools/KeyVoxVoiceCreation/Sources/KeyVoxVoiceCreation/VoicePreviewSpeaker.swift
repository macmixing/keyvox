import Foundation
import KeyVoxTTS

/// Speaks text with a new voice prompt through the same Speak runtime the app uses, before the
/// voice has a place in the app. The runtime only speaks the voices it knows, so the preview sets
/// up its own engine folder in which a known voice's slot holds the new prompt, and speaks it
/// without that voice's playback gain, at the new prompt's own loudness.
enum VoicePreviewSpeaker {
    static let defaultText = "Here is how this voice sounds reading something you copied. It should sound clear and natural, with the same warmth and pace as the recording it came from."

    /// The voice slot whose prompt file the preview replaces in its own folder.
    private static let previewSlot = KeyVoxTTSVoice.alba
    /// The seed a preview uses unless another is given. The same seed gives the same preview,
    /// so previews of different voices with one seed differ only by the voice.
    static let defaultSeed: UInt64 = 1

    static func speak(text: String, promptURL: URL, engineDirectoryURL: URL, seed: UInt64) async throws -> [Float] {
        let previewRootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("KeyVoxVoicePreview-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: previewRootURL) }

        let layout = KeyVoxTTSAssetLayout(rootDirectoryURL: previewRootURL)
        let slotDirectoryURL = layout.voiceDirectoryURL.appendingPathComponent(previewSlot.rawValue, isDirectory: true)
        try FileManager.default.createDirectory(at: slotDirectoryURL, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: layout.modelDirectoryURL, withDestinationURL: engineDirectoryURL)
        try FileManager.default.copyItem(
            at: promptURL,
            to: slotDirectoryURL.appendingPathComponent(VoicePromptFile.fileName, isDirectory: false)
        )

        let runtime = KeyVoxPocketTTSRuntime(assetLayout: layout, loadsBackgroundSafeModels: false)
        var samples: [Float] = []
        for try await frame in try await runtime.synthesizeStreaming(text: text, voice: previewSlot, seed: seed, playbackGainDecibels: 0) {
            samples.append(contentsOf: frame.samples)
        }
        return samples
    }
}
