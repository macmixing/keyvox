import SwiftUI

/// The play button beside a KeyVox Speak voice, which plays that voice's sample and pauses it.
/// Dimmed and disabled for a voice that has no sample.
struct SpeakVoicePreviewButton: View {
    @EnvironmentObject private var ttsPreviewPlayer: TTSPreviewPlayer
    let voice: AppSettingsStore.TTSVoice

    var body: some View {
        let isPlaying = ttsPreviewPlayer.isActive(for: voice) && ttsPreviewPlayer.isPlaying
        let canPlayPreview = ttsPreviewPlayer.hasPreview(for: voice)

        Button {
            ttsPreviewPlayer.togglePlayback(for: voice)
        } label: {
            Image(systemName: isPlaying ? "pause.circle" : "play.circle")
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(canPlayPreview ? .yellow : .white.opacity(0.28))
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canPlayPreview)
        .accessibilityLabel(
            isPlaying
                ? String(localized: "Pause \(voice.displayName) preview", comment: "VoiceOver label for the button that pauses a voice sample. The placeholder is the voice name, which stays in English.")
                : String(localized: "Play \(voice.displayName) preview", comment: "VoiceOver label for the button that plays a voice sample. The placeholder is the voice name, which stays in English.")
        )
    }
}
