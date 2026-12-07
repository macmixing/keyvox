import SwiftUI

/// The KeyVox Speak engine's card at the top of the voices screen: its status, the button that
/// downloads, deletes, or repairs it, and its progress while it downloads. The button only asks;
/// the screen confirms and acts.
struct SpeakVoicesEngineCard: View {
    @EnvironmentObject private var pocketTTSModelManager: PocketTTSModelManager
    @StateObject private var downloadNetworkMonitor = OnboardingDownloadNetworkMonitor()
    let onDownload: () -> Void
    let onDelete: () -> Void
    let onRepair: () -> Void

    var body: some View {
        let state = pocketTTSModelManager.sharedModelInstallState

        AppCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("KeyVox Speak Engine", comment: "Title of the row for the downloadable text-to-speech engine. KeyVox Speak is a brand name and stays in English.")
                            .font(.appFont(17))
                            .foregroundStyle(.white)

                        Text(statusText(for: state))
                            .font(.appFont(14, variant: .light))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if let percentageText = SpeakInstallProgressText.percentage(for: state) {
                        Text(percentageText)
                            .font(.appFont(14, variant: .medium))
                            .foregroundStyle(.yellow)
                    }

                    actionButton(for: state)
                }

                if case .failed(let message) = state {
                    Text(message)
                        .font(.appFont(12))
                        .foregroundStyle(.red)
                }

                if InlineWarningRules.showsSettingsTTSCellularDownloadWarning(
                    isOnCellular: downloadNetworkMonitor.isOnCellular,
                    sharedModelState: state
                ) {
                    InlineWarningRow(text: InlineWarningRow.Copy.cellularDownloadRecommended)
                }

                switch state {
                case .downloading(let progress), .installing(let progress):
                    ModelDownloadProgress(progress: progress, showLabel: false)
                case .notInstalled, .ready, .failed:
                    EmptyView()
                }
            }
        }
    }

    @ViewBuilder
    private func actionButton(for state: PocketTTSInstallState) -> some View {
        let isEnabled = !pocketTTSModelManager.isBusyInstallingAnotherTarget(sharedModel: true)

        switch state {
        case .notInstalled:
            AppActionButton(
                title: String(localized: "Download", comment: "Button on the KeyVox Speak Engine row that downloads the engine."),
                style: .primary,
                size: .compact,
                fontSize: 15,
                isEnabled: isEnabled,
                action: onDownload
            )
        case .ready:
            AppActionButton(
                title: String(localized: "Delete", comment: "Button on the KeyVox Speak Engine row that deletes the engine and its voices."),
                style: .destructive,
                size: .compact,
                fontSize: 15,
                isEnabled: isEnabled,
                action: onDelete
            )
        case .failed:
            AppActionButton(
                title: String(localized: "Repair", comment: "Button on the KeyVox Speak Engine row that retries a failed install."),
                style: .primary,
                size: .compact,
                fontSize: 15,
                isEnabled: isEnabled,
                action: onRepair
            )
        case .downloading, .installing:
            EmptyView()
        }
    }

    private func statusText(for state: PocketTTSInstallState) -> String {
        switch state {
        case .notInstalled:
            return String(localized: "Not installed (\(ApproximateDownloadSize.speakEngine))", comment: "Status on the KeyVox Speak Engine row when the engine is not installed. The value in parentheses is the approximate download size.")
        case .downloading:
            return String(localized: "Downloading KeyVox Speak engine.", comment: "Status on the KeyVox Speak Engine row while the engine downloads. KeyVox Speak is a brand name and stays in English.")
        case .installing:
            return String(localized: "Installing KeyVox Speak engine.", comment: "Status on the KeyVox Speak Engine row while the engine installs. KeyVox Speak is a brand name and stays in English.")
        case .ready:
            return ApproximateDownloadSize.speakEngine
        case .failed:
            return String(localized: "Install failed", comment: "Status on the KeyVox Speak Engine row when the engine failed to install.")
        }
    }
}
