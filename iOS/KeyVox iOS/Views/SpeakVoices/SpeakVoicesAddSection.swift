import SwiftUI

/// The voices that are not installed on the KeyVox Speak voices screen, under their heading: each
/// with its play button, its name, its download size and download button, a progress ring while
/// it downloads, or a repair button after a failed install. Only one download runs at a time, so
/// the other buttons wait while one does. The buttons only ask; the screen confirms and acts.
struct SpeakVoicesAddSection: View {
    @EnvironmentObject private var pocketTTSModelManager: PocketTTSModelManager
    /// The voices that are not installed, in the order shown.
    let voices: [AppSettingsStore.TTSVoice]
    let onDownload: (AppSettingsStore.TTSVoice) -> Void
    let onRepair: (AppSettingsStore.TTSVoice) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SpeakVoicesSectionHeading(title: SpeakVoicesCopy.addHeading)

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
        let state = pocketTTSModelManager.installState(for: voice)

        return HStack(spacing: 12) {
            SpeakVoicePreviewButton(voice: voice)

            VStack(alignment: .leading, spacing: 4) {
                Text(voice.displayName)
                    .font(.appFont(17))
                    .foregroundStyle(.white)

                if case .failed(let message) = state {
                    Text(message)
                        .font(.appFont(12))
                        .foregroundStyle(.red)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 13)

            trailingControl(for: voice, state: state)
        }
    }

    @ViewBuilder
    private func trailingControl(for voice: AppSettingsStore.TTSVoice, state: PocketTTSInstallState) -> some View {
        let isEnabled = !pocketTTSModelManager.isBusyInstallingAnotherTarget(voice: voice)

        switch state {
        case .notInstalled, .ready:
            Button {
                onDownload(voice)
            } label: {
                HStack(spacing: 8) {
                    Text(verbatim: downloadSizeText(for: voice))
                        .font(.appFont(14, variant: .light))
                        .foregroundStyle(.white.opacity(0.6))

                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 26, weight: .regular))
                        .foregroundStyle(isEnabled ? .yellow : .white.opacity(0.28))
                        .frame(width: 32, height: 32)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .accessibilityLabel(SpeakVoicesCopy.downloadLabel(for: voice))
            .accessibilityValue(downloadSizeText(for: voice))
        case .downloading(let progress), .installing(let progress):
            HStack(spacing: 8) {
                if let percentageText = SpeakInstallProgressText.percentage(for: state) {
                    Text(percentageText)
                        .font(.appFont(14, variant: .medium))
                        .foregroundStyle(.yellow)
                }

                SpeakVoiceDownloadRing(progress: progress)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(progressLabel(for: voice, state: state))
            .accessibilityValue(SpeakInstallProgressText.percentage(for: state) ?? "")
        case .failed:
            AppActionButton(
                title: String(localized: "Repair", comment: "Button on a KeyVox Speak voice row that retries a failed install."),
                style: .primary,
                size: .compact,
                fontSize: 15,
                isEnabled: isEnabled,
                action: { onRepair(voice) }
            )
        }
    }

    private func downloadSizeText(for voice: AppSettingsStore.TTSVoice) -> String {
        ApproximateDownloadSize.text(for: PocketTTSModelCatalog.approximateVoiceDownloadBytes(for: voice))
    }

    private func progressLabel(for voice: AppSettingsStore.TTSVoice, state: PocketTTSInstallState) -> String {
        if case .installing = state {
            return SpeakVoicesCopy.installingLabel(for: voice)
        }
        return SpeakVoicesCopy.downloadingLabel(for: voice)
    }
}
