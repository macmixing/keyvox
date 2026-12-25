import AppKit
import AVFoundation
import Foundation
import SwiftUI

struct OnboardingSetupScreen: View {
    private struct HeightPreferenceKey: PreferenceKey {
        static var defaultValue: CGFloat = OnboardingView.preferredWindowSize.height

        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
            value = max(value, nextValue())
        }
    }

    @ObservedObject private var downloader = ModelDownloader.shared
    @ObservedObject private var audioDeviceManager = AudioDeviceManager.shared
    @StateObject private var microphoneStepController = OnboardingMicrophoneStepController()
    @State private var accessibilityAuthorized = false
    @State private var accessibilityPollTimer: Timer?

    private let accessibilityPollInterval: TimeInterval = 0.3

    let onBack: () -> Void
    let onComplete: () -> Void
    let openSettings: () -> Void
    let beginMicrophoneAuthorization: () -> Void
    let beginAccessibilityAuthorization: () -> Void
    let endAccessibilityAuthorization: () -> Void
    let onPreferredHeightChange: (CGFloat) -> Void

    var body: some View {
        ZStack {
            VStack(spacing: 20) {
                VStack(spacing: 8) {
                    LogoBarView(size: 75)

                    VStack(spacing: 4) {
                        Text("Just a few steps...", comment: "Title of the onboarding setup screen.")
                            .font(.appFont(32))
                            .foregroundColor(.white)

                        Text("After this, you may never type again.", comment: "Subtitle of the onboarding setup screen.")
                            .font(.appFont(14, variant: .light))
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.top, 50)

                VStack(spacing: 12) {
                    OnboardingStepRow(
                        isCompleted: downloader.isModelDownloaded,
                        stepNumber: 1,
                        title: String(localized: "AI Model Setup", comment: "Title of the onboarding step that downloads the dictation model."),
                        description: "OpenAI Whisper Base (\(ApproximateDownloadSize.whisperBase))",
                        buttonTitle: downloader.isModelDownloaded ? String(localized: "Ready", comment: "Button on an onboarding setup step after the step is complete.") : (downloader.isDownloading ? String(localized: "Downloading...", comment: "Button on the onboarding step while the dictation model is downloading.") : String(localized: "Download", comment: "Button on the onboarding step that downloads the dictation model.")),
                        isActionInProgress: downloader.isDownloading,
                        action: setupModel
                    ) {
                        if downloader.isDownloading {
                            LabeledProgressBar(progress: downloader.progress, statusText: String(localized: "Downloading AI model.", comment: "Progress label on the onboarding step while the dictation model downloads."))
                                .padding(.top, 8)
                        } else if let error = downloader.errorMessage {
                            Text(error)
                                .font(.appFont(10, variant: .light))
                                .foregroundColor(.red)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.top, 8)
                        }
                    }

                    OnboardingStepRow(
                        isCompleted: microphoneStepController.isMicStepCompleted,
                        stepNumber: 2,
                        title: String(localized: "Microphone Access", comment: "Title of the onboarding step that asks for microphone access."),
                        description: String(localized: "KeyVox needs to hear you to transcribe.", comment: "Description of the Microphone Access onboarding step. KeyVox is a brand name and stays in English."),
                        buttonTitle: microphoneStepController.isMicStepCompleted ? String(localized: "Ready", comment: "Button on an onboarding setup step after the step is complete.") : String(localized: "Continue", comment: "Button on the Microphone Access onboarding step."),
                        action: requestMicrophoneAccess
                    )

                    OnboardingStepRow(
                        isCompleted: accessibilityAuthorized,
                        stepNumber: 3,
                        title: String(localized: "Accessibility Access", comment: "Title of the onboarding step that asks for macOS Accessibility access. Use the name macOS uses for Accessibility in this language."),
                        description: String(localized: "Required to paste text into other apps.", comment: "Description of the Accessibility Access onboarding step."),
                        buttonTitle: accessibilityAuthorized ? String(localized: "Ready", comment: "Button on an onboarding setup step after the step is complete.") : String(localized: "Open Settings", comment: "Button on the Accessibility Access onboarding step that opens System Settings. Use the name macOS uses for System Settings in this language."),
                        action: requestAccessibilityAccess
                    )
                }
                .padding(.horizontal, 30)

                VStack(spacing: 12) {
                    AppActionButton(
                        title: String(localized: "Start Using KeyVox", comment: "Button that finishes onboarding. KeyVox is a brand name and stays in English."),
                        style: .primary,
                        minWidth: 240,
                        fontSize: 18,
                        isEnabled: allStepsCompleted
                    ) {
                        onComplete()
                    }

                    Text("Complete all steps to proceed", comment: "Hint under the finish button on the onboarding setup screen.")
                        .font(.appFont(11, variant: .light))
                        .foregroundColor(.secondary.opacity(0.5))
                        .opacity(allStepsCompleted ? 0 : 1)
                }
            }
            .padding(.bottom, 32)
            .disabled(microphoneStepController.showMicSelectionPrompt)

            if microphoneStepController.showMicSelectionPrompt {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()

                OnboardingMicrophonePickerView(
                    selectedMicrophoneUID: $microphoneStepController.onboardingMicSelectionUID,
                    microphones: audioDeviceManager.pickerMicrophones,
                    onConfirm: microphoneStepController.confirmOnboardingMicrophoneSelection
                )
                .frame(width: 310)
                .padding(.horizontal, 20)
            }

            VStack {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.8))
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(MacAppTheme.cardFill))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "Back", comment: "VoiceOver label for the back button on the onboarding setup screen."))
                    .disabled(microphoneStepController.showMicSelectionPrompt)

                    Spacer()
                }

                Spacer()
            }
            .padding(.leading, 25)
            .padding(.trailing, 30)
            .padding(.top, 46)
            .padding(.bottom, 20)
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(
            GeometryReader { geometry in
                Color.clear.preference(
                    key: HeightPreferenceKey.self,
                    value: geometry.size.height
                )
            }
        )
        .frame(width: OnboardingView.preferredWindowSize.width)
        .frame(minHeight: OnboardingView.preferredWindowSize.height)
        .background(MacAppTheme.screenBackground)
        .onPreferenceChange(HeightPreferenceKey.self) { height in
            onPreferredHeightChange(max(OnboardingView.preferredWindowSize.height, height))
        }
        .onAppear {
            checkCurrentStatus()
            microphoneStepController.handleOnboardingAppear()
        }
        .onDisappear {
            accessibilityPollTimer?.invalidate()
            accessibilityPollTimer = nil
        }
        .onChange(of: audioDeviceManager.pickerMicrophones.map(\.id)) { _ in
            microphoneStepController.handleMicrophoneOptionsChanged()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            microphoneStepController.handleAppDidBecomeActive()
        }
        .animation(.spring(), value: allStepsCompleted)
    }

    private var allStepsCompleted: Bool {
        microphoneStepController.isMicStepCompleted && accessibilityAuthorized && downloader.isModelDownloaded
    }

    private func checkCurrentStatus() {
        accessibilityAuthorized = AccessibilityAccessRequester.hasAccessToAllApps
    }

    @MainActor
    private func requestMicrophoneAccess() {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        if status == .denied || status == .restricted {
            beginMicrophoneAuthorization()
        }
        microphoneStepController.requestMicAccess()
    }

    @MainActor
    private func requestAccessibilityAccess() {
        beginAccessibilityAuthorization()

        WindowManager.shared.requestAccessibilityAccess()

        if AccessibilityAccessRequester.hasAccessToAllApps {
            accessibilityAuthorized = true
            accessibilityPollTimer?.invalidate()
            accessibilityPollTimer = nil
            endAccessibilityAuthorization()
            return
        }

        accessibilityPollTimer?.invalidate()

        accessibilityPollTimer = Timer.scheduledTimer(withTimeInterval: accessibilityPollInterval, repeats: true) { timer in
            if AccessibilityAccessRequester.hasAccessToAllApps {
                DispatchQueue.main.async {
                    self.accessibilityAuthorized = true
                    self.endAccessibilityAuthorization()
                }
                timer.invalidate()
                accessibilityPollTimer = nil
            }
        }
    }

    private func setupModel() {
        downloader.downloadBaseModel()
    }
}

private struct OnboardingStepRow<Content: View>: View {
    let isCompleted: Bool
    let stepNumber: Int
    let title: String
    let description: String
    let buttonTitle: String
    let isActionInProgress: Bool
    let action: @MainActor () -> Void
    let extraContent: Content

    init(
        isCompleted: Bool,
        stepNumber: Int,
        title: String,
        description: String,
        buttonTitle: String,
        isActionInProgress: Bool = false,
        action: @escaping @MainActor () -> Void,
        @ViewBuilder extraContent: () -> Content = { EmptyView() }
    ) {
        self.isCompleted = isCompleted
        self.stepNumber = stepNumber
        self.title = title
        self.description = description
        self.buttonTitle = buttonTitle
        self.isActionInProgress = isActionInProgress
        self.action = action
        self.extraContent = extraContent()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 20) {
                ZStack {
                    Circle()
                        .fill(isCompleted ? Color.green : MacAppTheme.accent.opacity(0.2))
                        .frame(width: 32, height: 32)

                    if isCompleted {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                    } else {
                        Text("\(stepNumber)")
                            .font(.appFont(16))
                            .foregroundColor(.white)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.appFont(16))
                        .foregroundColor(.white)

                    Text(description)
                        .font(.appFont(12, variant: .light))
                        .foregroundColor(.secondary)
                }

                Spacer()

                AppActionButton(
                    title: buttonTitle,
                    style: isCompleted ? .secondary : .primary,
                    minWidth: 104,
                    isEnabled: !isActionDisabled,
                    action: action
                )
            }

            extraContent
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isCompleted ? Color.green.opacity(0.05) : MacAppTheme.tipFill)
        )
    }

    private var isActionDisabled: Bool {
        isCompleted || isActionInProgress
    }
}
