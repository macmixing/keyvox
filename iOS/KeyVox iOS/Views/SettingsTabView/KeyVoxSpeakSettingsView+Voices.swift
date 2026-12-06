import Foundation
import SwiftUI

extension KeyVoxSpeakSettingsView {
    /// The Speak Voice card: the voice in use and the button that opens the voices screen, then
    /// the row for the purchase that removes the daily limit while it is still locked.
    @ViewBuilder
    var ttsSection: some View {
        AppCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(AppTheme.accent.opacity(0.4))
                            .frame(width: 32, height: 32)

                        Image("speak-voice")
                            .resizable()
                            .renderingMode(.template)
                            .scaledToFit()
                            .frame(width: 18, height: 18)
                            .foregroundStyle(.yellow)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Speak Voice", comment: "Title of the KeyVox Speak settings card that opens the Speak engine and its voices, above the name of the voice KeyVox Speak reads copied text aloud with. Speak is a brand name and stays in English.")
                            .font(.appFont(18))
                            .foregroundStyle(.white)

                        Text(playbackVoiceSummaryText)
                            .font(.appFont(17))
                            .foregroundStyle(.yellow)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if installedPlaybackVoices.isEmpty {
                        AppActionButton(
                            title: String(localized: "Set Up", comment: "Button on the KeyVox Speak card, shown when no voice is installed, that opens the screen for downloading the Speak engine and voices."),
                            style: .primary,
                            size: .compact,
                            fontSize: 15
                        ) {
                            isVoicesScreenPresented = true
                        }
                    } else {
                        Button {
                            appHaptics.light()
                            isVoicesScreenPresented = true
                        } label: {
                            Text("Change", comment: "Button on the KeyVox Speak card that opens the screen for choosing, downloading, and deleting voices.")
                                .font(.appFont(16))
                                .foregroundStyle(.yellow)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 2)
                    }
                }

                Text(playbackVoiceDescriptionText)
                    .font(.appFont(15, variant: .light))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, alignment: .leading)

                if ttsPurchaseController.isTTSUnlocked == false {
                    Divider()
                        .overlay(.white.opacity(0.22))

                    ttsUnlockRow
                }
            }
        }
    }

    @ViewBuilder
    private var ttsUnlockRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                Text("KeyVox Speak Unlimited", comment: "Title of the row for the purchase that removes the daily KeyVox Speak limit. KeyVox Speak is a brand name and stays in English.")
                    .font(.appFont(17))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)

                AppActionButton(
                    title: String(localized: "Unlock", comment: "Button on the KeyVox Speak Unlimited row that opens the purchase."),
                    style: .primary,
                    size: .compact,
                    fontSize: 15,
                    action: {
                        appHaptics.light()
                        ttsPurchaseController.presentUnlockSheet()
                    }
                )
            }

            Text(ttsUnlockStatusText)
                .font(.appFont(14, variant: .light))
                .foregroundStyle(.white.opacity(0.7))
                .frame(maxWidth: .infinity, alignment: .leading)

            Text("Speak currently supports English only.", comment: "Note on the KeyVox Speak card explaining that reading aloud only supports English. Speak is a brand name and stays in English.")
                .font(.appFont(13, variant: .light))
                .foregroundStyle(.yellow.opacity(0.7))
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    var installedPlaybackVoices: [AppSettingsStore.TTSVoice] {
        pocketTTSModelManager.installedVoices()
    }

    var playbackVoiceSummaryText: String {
        if installedPlaybackVoices.contains(settingsStore.ttsVoice) {
            return settingsStore.ttsVoice.displayName
        }
        if let firstInstalledVoice = installedPlaybackVoices.first {
            return firstInstalledVoice.displayName
        }
        return String(localized: "No voice installed", comment: "Shown on the KeyVox Speak card in place of the selected voice name when no voice is installed.")
    }

    var playbackVoiceDescriptionText: String {
        if pocketTTSModelManager.isSharedModelReady() == false {
            return SpeakVoicesCopy.engineFirstAdvice
        }
        if installedPlaybackVoices.isEmpty {
            return String(localized: "Download a playback voice to let KeyVox read copied text aloud.", comment: "Description on the KeyVox Speak card when no voice is installed. KeyVox is a brand name and stays in English.")
        }
        return String(localized: "Choose which installed voice KeyVox uses when speaking copied text.", comment: "Description on the KeyVox Speak card when at least one voice is installed. KeyVox is a brand name and stays in English.")
    }

    var ttsUnlockStatusText: String {
        let remainingFreeSpeaks = ttsPurchaseController.remainingFreeTTSSpeaksToday
        return String(localized: "\(remainingFreeSpeaks) free speaks left today. Replay stays free for anything already generated.", comment: "Status on the KeyVox Speak Unlimited row in Speak settings showing how many free uses are left today. %lld is the number left; use plural forms. KeyVox Speak is a brand name and stays in English.")
    }
}
