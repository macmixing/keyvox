import Combine
import Foundation

/// Makes the file for a saved Speak off the main thread, then hands it to the share sheet. A file
/// that could not be made gives the warning haptic and shows no sheet.
@MainActor
final class TTSAudioShareController: ObservableObject {
    @Published private(set) var isPreparing = false
    /// The file for the share sheet to show; the sheet sets it back to nil when it closes.
    @Published var sharedFileURL: URL?

    func share(_ audio: TTSShareableAudio, appHaptics: AppHapticsEmitting) {
        guard isPreparing == false else { return }

        appHaptics.light()
        isPreparing = true

        Task { @MainActor in
            do {
                sharedFileURL = try await Task.detached(priority: .userInitiated) {
                    try TTSShareableAudioFile.make(from: audio)
                }.value
            } catch {
                appHaptics.warning()
            }
            isPreparing = false
        }
    }
}
