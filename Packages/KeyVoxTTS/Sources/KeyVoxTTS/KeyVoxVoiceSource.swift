import Foundation

/// The voices KeyVox makes itself and where they come from: one repository at one revision. Each
/// voice's prompt is `<voice>_audio_prompt.bin` inside `voicePromptDirectory`, encoded for the
/// engine in `PocketTTSModelSource` and published with the recording it was made from.
public enum KeyVoxVoiceSource {
    public static let repositoryID = "keyvox/speak-voices"
    public static let revision = "5e694a44686af3039dea1760d9df9e6244989341"

    /// Directory of a voice's prompt file in the repository.
    public static let voicePromptDirectory = "voices"

    public static func downloadURL(for path: String) -> URL {
        HuggingFaceFileURL.make(repositoryID: repositoryID, revision: revision, path: path)
    }
}
