import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct DictationShortcutSetupIntroControllerTests {
    @Test func completedExistingUserReceivesAutomaticPresentation() async throws {
        let defaults = makeDefaults()
        defaults.set(true, forKey: UserDefaultsKeys.App.hasCompletedOnboarding)
        let onboardingStore = OnboardingStore(
            defaults: defaults,
            runtimeFlags: RuntimeFlags(environment: [:])
        )
        let controller = DictationShortcutSetupIntroController(
            defaults: defaults,
            presentationDelayNanoseconds: 0
        )
        defer { withExtendedLifetime(onboardingStore) {} }

        let waitForCompletion = try #require(
            controller.schedulePresentationIfEligible(onboardingStore: onboardingStore)
        )
        await waitForCompletion()

        #expect(controller.isPresented)
        #expect(controller.hasPresentedThisLaunch)
    }

    @Test func firstLaunchOnboardingDoesNotReceiveAutomaticPresentation() {
        let defaults = makeDefaults()
        let onboardingStore = OnboardingStore(
            defaults: defaults,
            runtimeFlags: RuntimeFlags(environment: [:])
        )
        let controller = DictationShortcutSetupIntroController(
            defaults: defaults,
            presentationDelayNanoseconds: 0
        )

        let presentation = controller.schedulePresentationIfEligible(onboardingStore: onboardingStore)

        #expect(presentation == nil)
        #expect(controller.isPresented == false)
        #expect(controller.hasPresentedThisLaunch == false)
    }

    @Test func handledIntroductionDoesNotPresentAgain() {
        let defaults = makeDefaults()
        defaults.set(true, forKey: UserDefaultsKeys.App.hasCompletedOnboarding)
        let onboardingStore = OnboardingStore(
            defaults: defaults,
            runtimeFlags: RuntimeFlags(environment: [:])
        )
        let controller = DictationShortcutSetupIntroController(
            defaults: defaults,
            presentationDelayNanoseconds: 0
        )
        controller.markHandled()

        let presentation = controller.schedulePresentationIfEligible(onboardingStore: onboardingStore)

        #expect(presentation == nil)
        #expect(controller.isPresented == false)
        #expect(controller.wantsPresentationOnEligibleLaunch == false)
    }

    @Test func completingOnboardingDuringCurrentLaunchSuppressesAutomaticPresentation() {
        let defaults = makeDefaults()
        let onboardingStore = OnboardingStore(
            defaults: defaults,
            runtimeFlags: RuntimeFlags(environment: [:])
        )
        onboardingStore.completeOnboarding()
        let controller = DictationShortcutSetupIntroController(
            defaults: defaults,
            presentationDelayNanoseconds: 0
        )

        let presentation = controller.schedulePresentationIfEligible(onboardingStore: onboardingStore)

        #expect(presentation == nil)
        #expect(controller.isPresented == false)
    }

    private func makeDefaults() -> UserDefaults {
        let suiteName = "DictationShortcutSetupIntroControllerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }
}
