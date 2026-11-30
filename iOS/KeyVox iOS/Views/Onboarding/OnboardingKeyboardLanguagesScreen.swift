import SwiftUI

/// The onboarding step between the Dictation Shortcut guide and keyboard enablement: the keyboard's
/// language settings (`KeyboardLanguagesSettingsContent`, the same ones Settings shows) so the
/// keyboard already types in the user's languages and layouts when it is first turned on.
struct OnboardingKeyboardLanguagesScreen: View {
    @Environment(\.appHaptics) private var appHaptics
    @EnvironmentObject private var onboardingStore: OnboardingStore

    var body: some View {
        OnboardingNavigationStack {
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Choose your keyboard languages", comment: "Title of the onboarding screen, before the user turns on the KeyVox keyboard, that chooses the languages and letter layouts the keyboard types in.")
                                .font(.appFont(30))
                                .foregroundStyle(.white)

                            Text("Pick the languages your keyboard types in and the layout for each. You can change this anytime in Settings.", comment: "Instructions on the onboarding keyboard languages screen. Settings is the KeyVox app's Settings tab.")
                                .font(.appFont(17, variant: .light))
                                .foregroundStyle(.white.opacity(0.72))
                        }

                        KeyboardLanguagesSettingsContent()
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.horizontal, AppTheme.screenPadding)
                    .appReadableWidth(horizontalPadding: AppTheme.screenPadding)
                    .padding(.top, AppTheme.screenPadding)
                    .padding(.bottom, 20)
                }

                AppActionButton(
                    title: String(localized: "Continue", comment: "Button on the onboarding keyboard languages screen that moves on to keyboard setup."),
                    style: .primary,
                    fillsWidth: true,
                    fontSize: 20,
                    action: continueToKeyboardSetup
                )
                .padding(.horizontal, AppTheme.screenPadding)
                .appReadableWidth(horizontalPadding: AppTheme.screenPadding)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
            .background(AppTheme.screenBackground.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: returnToDictationShortcutSetup) {
                        Label(String(localized: "Back", comment: "Toolbar button that goes back to the previous onboarding screen."), systemImage: "chevron.left")
                    }
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
    }

    private func continueToKeyboardSetup() {
        appHaptics.medium()
        onboardingStore.continueToKeyboardSetup()
    }

    private func returnToDictationShortcutSetup() {
        appHaptics.light()
        onboardingStore.beginDictationShortcutSetup()
    }
}
