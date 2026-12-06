import SwiftUI

/// The KeyVox Speak engine and voices, opened full screen from the Speak Voice card in KeyVox
/// Speak settings: the engine's card, then, once the engine is installed, the installed voices to
/// choose the one in use from and the voices that can be added, with a button at the bottom that
/// closes the screen. Every download and every delete asks first; the screen owns those
/// confirmations and carries them out.
struct SpeakVoicesScreen: View {
    @EnvironmentObject private var pocketTTSModelManager: PocketTTSModelManager
    @EnvironmentObject private var ttsPreviewPlayer: TTSPreviewPlayer
    @State private var pendingDownloadConfirmation: PendingDownloadConfirmation?
    @State private var pendingDeletionConfirmation: SettingsPendingDeletionConfirmation?
    @State private var isEditingInstalledVoices = false
    let onDone: () -> Void

    var body: some View {
        let installedVoices = pocketTTSModelManager.installedVoices()
        let addableVoices = AppSettingsStore.TTSVoice.userFacingCases.filter { installedVoices.contains($0) == false }

        AppScrollScreen {
            VStack(alignment: .leading, spacing: 20) {
                header(hasInstalledVoice: installedVoices.isEmpty == false)

                SpeakVoicesEngineCard(
                    onDownload: { pendingDownloadConfirmation = .sharedTTSModel },
                    onDelete: { pendingDeletionConfirmation = .sharedTTSModel },
                    onRepair: { pendingDownloadConfirmation = .sharedTTSModel }
                )

                if pocketTTSModelManager.isSharedModelReady() {
                    if installedVoices.isEmpty == false {
                        SpeakVoicesInstalledSection(
                            voices: installedVoices,
                            isEditing: $isEditingInstalledVoices,
                            onDelete: { pendingDeletionConfirmation = .ttsVoice($0) }
                        )
                    }

                    if addableVoices.isEmpty == false {
                        SpeakVoicesAddSection(
                            voices: addableVoices,
                            onDownload: { pendingDownloadConfirmation = .ttsVoice($0) },
                            onRepair: { pendingDownloadConfirmation = .ttsVoice($0) }
                        )
                    }
                }
            }
            .animation(.easeInOut(duration: 0.2), value: installedVoices)
        }
        .safeAreaInset(edge: .bottom) {
            AppActionButton(
                title: SpeakVoicesCopy.doneTitle,
                style: .primary,
                fillsWidth: true,
                fontSize: 20,
                action: onDone
            )
            .padding(.horizontal, AppTheme.screenPadding)
            .appReadableWidth(horizontalPadding: AppTheme.screenPadding)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .background(AppTheme.screenBackground.opacity(0.98))
        }
        .downloadConfirmation($pendingDownloadConfirmation, onConfirm: performDownloadConfirmation)
        .settingsDeletionConfirmation($pendingDeletionConfirmation, onConfirm: performDeletionConfirmation)
        .onChange(of: installedVoices.isEmpty) { _, hasNoInstalledVoice in
            if hasNoInstalledVoice {
                isEditingInstalledVoices = false
            }
        }
        .onDisappear {
            ttsPreviewPlayer.stop()
        }
    }

    private func header(hasInstalledVoice: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(SpeakVoicesCopy.screenTitle)
                .font(.appFont(30))
                .foregroundStyle(.white)

            Text(advice(hasInstalledVoice: hasInstalledVoice))
                .font(.appFont(17, variant: .light))
                .foregroundStyle(.yellow.opacity(0.78))
        }
    }

    private func advice(hasInstalledVoice: Bool) -> String {
        if pocketTTSModelManager.isSharedModelReady() == false {
            return SpeakVoicesCopy.engineFirstAdvice
        }
        return hasInstalledVoice ? SpeakVoicesCopy.chooseAdvice : SpeakVoicesCopy.previewAdvice
    }

    /// Starts the download a confirmed prompt asked for. A failed install is cleared away first,
    /// so the download starts over.
    private func performDownloadConfirmation(_ confirmation: PendingDownloadConfirmation) {
        switch confirmation {
        case .dictationModel, .keyVoxVibesAI, .ttsVoiceWithSharedModel:
            break
        case .sharedTTSModel:
            if case .failed = pocketTTSModelManager.sharedModelInstallState {
                pocketTTSModelManager.repairSharedModelIfNeeded()
            } else {
                pocketTTSModelManager.downloadSharedModel()
            }
        case .ttsVoice(let voice):
            if case .failed = pocketTTSModelManager.installState(for: voice) {
                pocketTTSModelManager.repairVoiceIfNeeded(voice)
            } else {
                pocketTTSModelManager.downloadVoice(voice)
            }
        }
    }

    private func performDeletionConfirmation(_ confirmation: SettingsPendingDeletionConfirmation) {
        switch confirmation {
        case .dictationModel, .keyVoxVibesAI, .learnedWords, .keyboardToolbar:
            break
        case .sharedTTSModel:
            pocketTTSModelManager.deleteSharedModel()
        case .ttsVoice(let voice):
            pocketTTSModelManager.deleteVoice(voice)
        }
    }
}
