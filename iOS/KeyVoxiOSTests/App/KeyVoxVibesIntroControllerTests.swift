import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct KeyVoxVibesIntroControllerTests {
    @Test func schedulesOnEligibleLaunchWhenUnseenAndUnused() async throws {
        let harness = makeHarness(hasCompletedOnboarding: true)
        defer { harness.cleanup() }

        let controller = makeController(harness: harness)
        let waitForCompletion = try #require(controller.schedulePresentationIfEligible())
        await waitForCompletion()

        #expect(controller.isPresented == true)
    }

    @Test func delayedScheduleStillPresentsWhenEligibilityStaysValid() async throws {
        let harness = makeHarness(hasCompletedOnboarding: true)
        defer { harness.cleanup() }
        let controller = KeyVoxVibesIntroController(
            defaults: harness.defaults,
            presentationDelayNanoseconds: 5_000_000
        )

        let waitForCompletion = try #require(controller.schedulePresentationIfEligible())
        #expect(controller.isPresented == false)
        await waitForCompletion()

        #expect(controller.isPresented == true)
    }

    @Test func doesNotShowOverOnboarding() async throws {
        let harness = makeHarness(hasCompletedOnboarding: false)
        defer { harness.cleanup() }

        let controller = makeController(harness: harness)
        controller.handleAppDidBecomeActive(
            onboardingStore: harness.onboardingStore,
            isShowingReturnToHost: false
        )
        await settlePresentationTask()

        #expect(controller.isPresented == false)
    }

    @Test func doesNotShowOverReturnToHost() async throws {
        let harness = makeHarness(hasCompletedOnboarding: true)
        defer { harness.cleanup() }
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.shouldShowKeyVoxVibesIntroOnNextEligibleLaunch)

        let controller = makeController(harness: harness)
        controller.handleAppDidBecomeActive(
            onboardingStore: harness.onboardingStore,
            isShowingReturnToHost: true
        )
        await settlePresentationTask()

        #expect(controller.isPresented == false)
    }

    @Test func sceneBOnlyPresentationPathIsAvailable() async throws {
        let harness = makeHarness(hasCompletedOnboarding: true)
        defer { harness.cleanup() }

        let controller = makeController(harness: harness)
        controller.present(introPresentation: .usageOnly)

        #expect(controller.isPresented == true)
        #expect(controller.introPresentation == .usageOnly)
    }

    @Test(arguments: [
        UserDefaultsKeys.App.hasSeenKeyVoxVibesIntro,
        UserDefaultsKeys.App.hasInteractedWithKeyVoxVibes,
        UserDefaultsKeys.App.vibesTrialStartedAt,
    ])
    func peopleWhoKnowVibesAreToldItIsBetterAndFree(historyKey: String) async throws {
        let harness = makeHarness(hasCompletedOnboarding: true)
        defer { harness.cleanup() }
        let isDate = historyKey == UserDefaultsKeys.App.vibesTrialStartedAt
        harness.defaults.set(isDate ? Date(timeIntervalSince1970: 0) : true, forKey: historyKey)

        let controller = makeController(harness: harness)
        controller.settleUpdateAudience()
        #expect(controller.wantsPresentationOnEligibleLaunch)
        let waitForCompletion = try #require(controller.schedulePresentationIfEligible())
        await waitForCompletion()

        #expect(controller.isPresented)
        #expect(controller.introPresentation == .update(hasPurchasedVibes: false, isVibesAIInstalled: false))
        #expect(controller.introPresentation.displayedScenes == [.update(hasPurchasedVibes: false), .c])
    }

    @Test func peopleWhoBoughtVibesAreThankedInsteadOfToldItIsFree() async throws {
        let harness = makeHarness(hasCompletedOnboarding: true)
        defer { harness.cleanup() }
        harness.defaults.set(Date(timeIntervalSince1970: 0), forKey: UserDefaultsKeys.App.vibesTrialStartedAt)
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.isVibesUnlocked)

        let controller = makeController(harness: harness, isVibesAIInstalled: true)
        controller.settleUpdateAudience()
        let waitForCompletion = try #require(controller.schedulePresentationIfEligible())
        await waitForCompletion()

        #expect(controller.introPresentation.displayedScenes == [.update(hasPurchasedVibes: true)])
    }

    @Test func someoneNewToVibesGetsTheIntroAndNeverTheUpdate() async throws {
        let harness = makeHarness(hasCompletedOnboarding: true)
        defer { harness.cleanup() }

        let firstLaunch = makeController(harness: harness)
        firstLaunch.settleUpdateAudience()
        let waitForCompletion = try #require(firstLaunch.schedulePresentationIfEligible())
        await waitForCompletion()
        #expect(firstLaunch.introPresentation == .full)
        firstLaunch.dismiss()

        let laterLaunch = makeController(harness: harness, isVibesAIInstalled: true)
        laterLaunch.settleUpdateAudience()
        #expect(laterLaunch.wantsPresentationOnEligibleLaunch == false)
        #expect(laterLaunch.schedulePresentationIfEligible() == nil)
    }

    @Test func launchingBeforeSavedStateIsReadableDoesNotDecideWhoGetsTheUpdate() {
        let harness = makeHarness(hasCompletedOnboarding: true)
        defer { harness.cleanup() }
        var isSavedStateReadable = false
        let controller = KeyVoxVibesIntroController(
            defaults: harness.defaults,
            isSavedStateReadable: { isSavedStateReadable },
            presentationDelayNanoseconds: 0
        )

        controller.settleUpdateAudience()
        #expect(harness.defaults.object(forKey: UserDefaultsKeys.App.hasSeenKeyVoxVibesUpdate) == nil)

        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxVibesIntro)
        #expect(controller.wantsPresentationOnEligibleLaunch == false)
        isSavedStateReadable = true
        #expect(controller.wantsPresentationOnEligibleLaunch)
    }

    @Test func updateShowsOnce() async throws {
        let harness = makeHarness(hasCompletedOnboarding: true)
        defer { harness.cleanup() }
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxVibesIntro)

        let controller = makeController(harness: harness)
        controller.settleUpdateAudience()
        let waitForCompletion = try #require(controller.schedulePresentationIfEligible())
        await waitForCompletion()
        controller.dismiss()

        let laterLaunch = makeController(harness: harness)
        laterLaunch.settleUpdateAudience()
        #expect(laterLaunch.wantsPresentationOnEligibleLaunch == false)
    }

    @Test func closingASheetTheUserOpenedKeepsTheUpdateWaiting() async throws {
        let harness = makeHarness(hasCompletedOnboarding: true)
        defer { harness.cleanup() }
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxVibesIntro)

        let controller = makeController(harness: harness)
        controller.settleUpdateAudience()
        let waitForCompletion = try #require(controller.schedulePresentationIfEligible())
        await waitForCompletion()
        controller.markIntroSeen()

        #expect(controller.isPresented == false)
        #expect(controller.wantsPresentationOnEligibleLaunch)
    }

    private func makeHarness(hasCompletedOnboarding: Bool) -> KeyVoxVibesIntroHarness {
        let suiteName = "KeyVoxVibesIntroControllerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defaults.set(hasCompletedOnboarding, forKey: UserDefaultsKeys.App.hasCompletedOnboarding)
        defaults.set(hasCompletedOnboarding, forKey: UserDefaultsKeys.App.hasCompletedOnboardingWelcome)
        return KeyVoxVibesIntroHarness(
            defaults: defaults,
            onboardingStore: OnboardingStore(defaults: defaults, runtimeFlags: RuntimeFlags(environment: [:])),
            suiteName: suiteName
        )
    }

    private func makeController(
        harness: KeyVoxVibesIntroHarness,
        isVibesAIInstalled: Bool = false
    ) -> KeyVoxVibesIntroController {
        KeyVoxVibesIntroController(
            defaults: harness.defaults,
            isVibesAIInstalled: { isVibesAIInstalled },
            presentationDelayNanoseconds: 0
        )
    }

    private func settlePresentationTask() async {
        for _ in 0..<5 {
            await Task.yield()
        }
    }
}

@MainActor
private final class KeyVoxVibesIntroHarness {
    let defaults: UserDefaults
    let onboardingStore: OnboardingStore
    private let suiteName: String

    init(defaults: UserDefaults, onboardingStore: OnboardingStore, suiteName: String) {
        self.defaults = defaults
        self.onboardingStore = onboardingStore
        self.suiteName = suiteName
    }

    func cleanup() {
        defaults.removePersistentDomain(forName: suiteName)
    }
}
