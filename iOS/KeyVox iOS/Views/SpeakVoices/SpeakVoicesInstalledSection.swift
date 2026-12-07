import SwiftUI

/// The installed voices on the KeyVox Speak voices screen, under their heading: each with its
/// play button, its name, and a check circle on the one in use. Tapping a voice makes it the one
/// in use. The heading's button swaps the check circles for delete buttons, which only ask; the
/// screen confirms and deletes.
struct SpeakVoicesInstalledSection: View {
    @Environment(\.appHaptics) private var appHaptics
    @EnvironmentObject private var pocketTTSModelManager: PocketTTSModelManager
    @EnvironmentObject private var settingsStore: AppSettingsStore
    /// The installed voices, in the order shown.
    let voices: [AppSettingsStore.TTSVoice]
    @Binding var isEditing: Bool
    let onDelete: (AppSettingsStore.TTSVoice) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SpeakVoicesSectionHeading(
                title: SpeakVoicesCopy.installedHeading,
                actionTitle: isEditing ? SpeakVoicesCopy.doneTitle : SpeakVoicesCopy.editTitle
            ) {
                appHaptics.light()
                withAnimation(.easeInOut(duration: 0.2)) {
                    isEditing.toggle()
                }
            }

            AppCard(
                contentInsets: EdgeInsets(
                    top: 0,
                    leading: AppTheme.cardPadding,
                    bottom: 4,
                    trailing: AppTheme.cardPadding
                )
            ) {
                VStack(spacing: 0) {
                    ForEach(Array(voices.enumerated()), id: \.element) { index, voice in
                        row(for: voice)

                        if index < voices.count - 1 {
                            Divider()
                                .overlay(.white.opacity(0.14))
                        }
                    }
                }
            }
        }
    }

    private func row(for voice: AppSettingsStore.TTSVoice) -> some View {
        HStack(spacing: 12) {
            SpeakVoicePreviewButton(voice: voice)

            if isEditing {
                Text(voice.displayName)
                    .font(.appFont(17))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 13)

                AppActionButton(
                    title: String(localized: "Delete", comment: "Button on a KeyVox Speak voice row that deletes the voice."),
                    style: .destructive,
                    size: .compact,
                    fontSize: 15,
                    isEnabled: !pocketTTSModelManager.isBusyInstallingAnotherTarget(voice: voice),
                    action: { onDelete(voice) }
                )
            } else {
                useButton(for: voice)
            }
        }
    }

    private func useButton(for voice: AppSettingsStore.TTSVoice) -> some View {
        let isInUse = voiceInUse == voice

        return Button {
            appHaptics.light()
            settingsStore.ttsVoice = voice
        } label: {
            HStack(spacing: 12) {
                Text(voice.displayName)
                    .font(.appFont(17))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: isInUse ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(isInUse ? .yellow : .white.opacity(0.3))
            }
            .contentShape(Rectangle())
            .padding(.vertical, 13)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isInUse ? .isSelected : [])
    }

    /// The voice KeyVox Speak reads with: the chosen one when it is installed, otherwise the
    /// first installed one.
    private var voiceInUse: AppSettingsStore.TTSVoice {
        pocketTTSModelManager.effectiveVoice(preferredVoice: settingsStore.ttsVoice)
    }
}
