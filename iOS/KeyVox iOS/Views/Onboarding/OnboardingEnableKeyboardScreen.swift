import Foundation
import SwiftUI
import UIKit

struct OnboardingEnableKeyboardScreen: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.appHaptics) private var appHaptics
    @EnvironmentObject private var onboardingStore: OnboardingStore
    @StateObject private var keyboardAccessProbe: OnboardingKeyboardAccessProbe
    @State private var isVideoReady = false

    @MainActor
    init(keyboardAccessProbe: OnboardingKeyboardAccessProbe? = nil) {
        _keyboardAccessProbe = StateObject(
            wrappedValue: keyboardAccessProbe ?? OnboardingKeyboardAccessProbe()
        )
    }

    var body: some View {
        OnboardingNavigationStack {
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("Enable Keyboard", comment: "Title of the onboarding screen that asks the user to turn on the KeyVox keyboard.")
                            .font(.appFont(30))
                            .foregroundStyle(.white)

                        Text("Enable KeyVox’s keyboard and turn on Allow Full Access in Settings, then come back here.", comment: "Instructions on the onboarding Enable Keyboard screen. KeyVox is a brand name and stays in English; use Apple's official names for Allow Full Access and Settings in this language.")
                            .font(.appFont(17, variant: .light))
                            .foregroundStyle(.white.opacity(0.72))

                        LoopingVideoPlayer(
                            videoName: "EnableKeyboard",
                            isReady: $isVideoReady
                        )
                        .aspectRatio(1024.0 / 700.0, contentMode: .fit)
                        .frame(maxWidth: 350)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)

                        if SetupVideoCaption.isShown {
                            SetupVideoCaptionView(
                                text: String(localized: "In “Keyboards,” turn on KeyVox, then turn on “Allow Full Access.”", comment: "Caption under the onboarding video that shows the keyboard settings, shown in place of the video's English words. Use Apple's official names for Keyboards and Allow Full Access in this language, matching the Enable Keyboard instructions. KeyVox is a brand name and stays in English.")
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.horizontal, AppTheme.screenPadding)
                    .appReadableWidth(horizontalPadding: AppTheme.screenPadding)
                    .padding(.top, AppTheme.screenPadding)
                    .padding(.bottom, 20)
                }

                AppActionButton(
                    title: String(localized: "Open Settings", comment: "Button on the onboarding Enable Keyboard screen that opens the Settings app. Use Apple's official name for Settings in this language."),
                    style: .primary,
                    fillsWidth: true,
                    fontSize: 20,
                    action: openKeyboardSettings
                )
                .padding(.horizontal, AppTheme.screenPadding)
                .appReadableWidth(horizontalPadding: AppTheme.screenPadding)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
            .background(AppTheme.screenBackground.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: returnToKeyboardLanguageSetup) {
                        Label(String(localized: "Back", comment: "Toolbar button that goes back to the previous onboarding screen."), systemImage: "chevron.left")
                    }
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .task {
            refreshKeyboardState()
        }
        .onChange(of: scenePhase, initial: false) { _, newPhase in
            guard newPhase == .active else { return }
            refreshKeyboardState()
        }
        .onChange(of: keyboardAccessProbe.isKeyboardEnabledInSystemSettings, initial: false) { _, _ in
            armKeyboardTourIfReady()
        }
    }

    private func openKeyboardSettings() {
        guard let bundleIdentifier = Bundle.main.bundleIdentifier,
              let url = URL(string: "App-prefs:\(bundleIdentifier)") else {
            return
        }

        appHaptics.light()
        KeyVoxIPCBridge.clearKeyboardOnboardingPresentation()
        UIApplication.shared.open(url)
    }

    private func returnToKeyboardLanguageSetup() {
        appHaptics.light()
        onboardingStore.beginKeyboardLanguageSetup()
    }

    private func refreshKeyboardState() {
        keyboardAccessProbe.refresh()
        armKeyboardTourIfReady()
    }

    private func armKeyboardTourIfReady() {
        onboardingStore.armPendingKeyboardTourRouteIfNeeded(
            isKeyboardEnabledInSystemSettings: keyboardAccessProbe.isKeyboardEnabledInSystemSettings
        )
    }
}
