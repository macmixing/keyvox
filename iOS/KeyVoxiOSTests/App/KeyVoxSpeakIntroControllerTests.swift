import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct KeyVoxSpeakIntroControllerTests {
    @Test func newPeopleGetTheFullIntroEvenWithTheEngineInstalled() async throws {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }

        let controller = harness.makeController(isSharedModelInstalled: true)
        let waitForCompletion = try #require(controller.schedulePresentationIfEligible())
        await waitForCompletion()

        #expect(controller.isPresented)
        #expect(controller.introPresentation.displayedScenes == KeyVoxSpeakSheetView.IntroPresentation.full.displayedScenes)
    }

    @Test func existingPeopleWithTheEngineGetTheFasterIntroOnce() async throws {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakIntro)
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasUsedKeyVoxSpeak)

        let controller = harness.makeController(isSharedModelInstalled: true)
        #expect(controller.wantsPresentationOnEligibleLaunch)
        let waitForCompletion = try #require(controller.schedulePresentationIfEligible())
        await waitForCompletion()

        #expect(controller.isPresented)
        #expect(controller.introPresentation.displayedScenes == KeyVoxSpeakSheetView.IntroPresentation.fasterIntroduction.displayedScenes)

        controller.dismiss()
        #expect(harness.defaults.bool(forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakFasterIntro))
        #expect(controller.isFasterIntroEligible == false)

        let repeatPresentation = controller.schedulePresentationIfEligible()

        #expect(repeatPresentation == nil)
        #expect(controller.isPresented == false)
    }

    @Test func existingPeopleWithoutTheEngineDoNotGetTheFasterIntro() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakIntro)

        let controller = harness.makeController(isSharedModelInstalled: false)
        let presentation = controller.schedulePresentationIfEligible()

        #expect(presentation == nil)
        #expect(controller.isPresented == false)
        #expect(controller.wantsPresentationOnEligibleLaunch == false)
    }

    @Test func finishingAnIntroWithTheSpeakAnywhereStepsMarksTheFasterIntroSeen() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }

        let controller = harness.makeController(isSharedModelInstalled: true)
        controller.present(introPresentation: .full)
        controller.dismiss()

        #expect(harness.defaults.bool(forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakFasterIntro))
        #expect(controller.isFasterIntroEligible == false)
    }

    @Test func aSheetWithoutTheSpeakAnywhereStepsLeavesTheFasterIntroUnseen() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasUsedKeyVoxSpeak)

        let controller = harness.makeController(isSharedModelInstalled: true)
        controller.present(
            introPresentation: .init(
                displayedScenes: [.b],
                initialScene: .b,
                sceneCTitleOverride: nil,
                hidesSetupSceneWhenReady: false
            )
        )
        controller.dismiss()

        #expect(harness.defaults.bool(forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakFasterIntro) == false)
        #expect(controller.isFasterIntroEligible)
    }

    @Test func helpLeavesOutThePastePageUntilIOSAsksToPaste() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }

        let controller = harness.makeController(isSharedModelInstalled: true)
        for hasInstalledSpeakAssets in [false, true] {
            controller.presentHelp(hasInstalledSpeakAssets: hasInstalledSpeakAssets)
            #expect(controller.introPresentation.displayedScenes.contains(.paste) == false)
        }
    }

    @Test func helpEndsOnThePastePageOnceIOSHasAskedToPaste() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }

        let controller = harness.makeController(isSharedModelInstalled: true)
        controller.markPasteSetupDue()
        controller.presentHelp(hasInstalledSpeakAssets: true)
        #expect(controller.introPresentation.displayedScenes.last == .paste)
        controller.dismiss()

        controller.handleAppDidEnterBackground()
        controller.presentHelp(hasInstalledSpeakAssets: false)
        #expect(controller.introPresentation.displayedScenes.last == .paste)
        controller.dismiss()

        controller.present(introPresentation: .pasteSetup)
        controller.dismiss()
        for hasInstalledSpeakAssets in [false, true] {
            controller.presentHelp(hasInstalledSpeakAssets: hasInstalledSpeakAssets)
            #expect(controller.introPresentation.displayedScenes.last == .paste)
        }
    }

    @Test func thePasteSetupShowsOnceTheNextTimeKeyVoxOpensAfterSpeakReadsTextFromAnotherApp() async throws {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        let controller = harness.makeController(isSharedModelInstalled: true)

        controller.markPasteSetupDue()
        #expect(controller.schedulePasteSetupPresentation(isShowingOnboarding: false, isShowingReturnToHost: false) == nil)
        #expect(controller.isPresented == false)

        controller.handleAppDidEnterBackground()
        let waitForCompletion = try #require(
            controller.schedulePasteSetupPresentation(isShowingOnboarding: false, isShowingReturnToHost: false)
        )
        await waitForCompletion()
        #expect(controller.isPresented)
        #expect(controller.introPresentation.displayedScenes == KeyVoxSpeakSheetView.IntroPresentation.pasteSetup.displayedScenes)

        controller.dismiss()
        controller.markPasteSetupDue()
        controller.handleAppDidEnterBackground()
        #expect(controller.schedulePasteSetupPresentation(isShowingOnboarding: false, isShowingReturnToHost: false) == nil)
        #expect(controller.isPresented == false)
    }

    @Test func thePasteSetupWaitsWhileOnboardingOrTheReturnToHostScreenShows() async throws {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        let controller = harness.makeController(isSharedModelInstalled: true)
        controller.markPasteSetupDue()
        controller.handleAppDidEnterBackground()

        #expect(controller.schedulePasteSetupPresentation(isShowingOnboarding: true, isShowingReturnToHost: false) == nil)
        #expect(controller.schedulePasteSetupPresentation(isShowingOnboarding: false, isShowingReturnToHost: true) == nil)
        #expect(controller.isPresented == false)

        let waitForCompletion = try #require(
            controller.schedulePasteSetupPresentation(isShowingOnboarding: false, isShowingReturnToHost: false)
        )
        await waitForCompletion()
        #expect(controller.isPresented)
    }

    @Test func thePasteSetupWaitsForSpeaksCheckmark() async throws {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        var isSpeakWaitingForCheckmark = true
        let controller = KeyVoxSpeakIntroController(
            defaults: harness.defaults,
            isSpeakWaitingForCheckmark: { isSpeakWaitingForCheckmark },
            presentationDelayNanoseconds: 0
        )
        controller.markPasteSetupDue()
        controller.handleAppDidEnterBackground()

        let waitForCompletion = try #require(
            controller.schedulePasteSetupPresentation(isShowingOnboarding: false, isShowingReturnToHost: false)
        )
        await settlePresentationTask()
        #expect(controller.isPresented == false)

        isSpeakWaitingForCheckmark = false
        await waitForCompletion()
        #expect(controller.isPresented)
        #expect(controller.introPresentation.displayedScenes == KeyVoxSpeakSheetView.IntroPresentation.pasteSetup.displayedScenes)
    }

    @Test func speakStartingLeavesThePasteSetupOpenAndUnseen() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        let controller = harness.makeController(isSharedModelInstalled: true)

        controller.present(introPresentation: .pasteSetup)
        controller.markFeatureUsed()

        #expect(controller.isPresented)
        #expect(harness.defaults.bool(forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakPasteSetup) == false)
    }

    @Test func thePasteSetupLeavesTheFasterIntroUnseen() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasUsedKeyVoxSpeak)
        let controller = harness.makeController(isSharedModelInstalled: true)

        controller.present(introPresentation: .pasteSetup)
        controller.dismiss()

        #expect(controller.isFasterIntroEligible)
    }

    @Test func peopleWhoSetUpSpeakAfterThisVersionNeverGetTheFasterIntro() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        var isEngineInstalled = false
        let controller = KeyVoxSpeakIntroController(
            defaults: harness.defaults,
            isSharedModelInstalled: { isEngineInstalled },
            presentationDelayNanoseconds: 0
        )
        controller.markDeferredUntilNextEligibleLaunch()
        #expect(controller.isFasterIntroEligible == false)

        isEngineInstalled = true
        controller.markFeatureUsed()
        let presentation = controller.schedulePresentationIfEligible()

        #expect(presentation == nil)
        #expect(controller.isFasterIntroEligible == false)
        #expect(controller.isPresented == false)
    }

    @Test func theFasterIntroAudienceIsSettledOnlyOnce() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasUsedKeyVoxSpeak)
        var isEngineInstalled = true
        let controller = KeyVoxSpeakIntroController(
            defaults: harness.defaults,
            isSharedModelInstalled: { isEngineInstalled },
            presentationDelayNanoseconds: 0
        )
        #expect(controller.isFasterIntroEligible)

        isEngineInstalled = false
        #expect(controller.isFasterIntroEligible == false)
        isEngineInstalled = true
        #expect(controller.isFasterIntroEligible)
    }

    @Test func aForcedIntroKeepsAnOpenSheetsPages() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        let controller = KeyVoxSpeakIntroController(
            defaults: harness.defaults,
            forcePresentation: true,
            presentationDelayNanoseconds: 0
        )
        controller.presentHelp(hasInstalledSpeakAssets: true)
        let helpScenes = controller.introPresentation.displayedScenes

        controller.schedulePresentationIfEligible()

        #expect(controller.introPresentation.displayedScenes == helpScenes)
    }

    @Test func speakStartingLeavesASheetWithTheTryItPageOpen() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        let controller = harness.makeController(isSharedModelInstalled: true)
        let phonePages = SpeakAnywhereSetupPage.pages(hasActionButton: true)
        let noActionButtonPages = SpeakAnywhereSetupPage.pages(hasActionButton: false)

        for presentation in [
            KeyVoxSpeakSheetView.IntroPresentation.full(speakAnywherePages: phonePages),
            KeyVoxSpeakSheetView.IntroPresentation.fasterIntroduction(speakAnywherePages: phonePages),
            KeyVoxSpeakSheetView.IntroPresentation.full(speakAnywherePages: noActionButtonPages),
            KeyVoxSpeakSheetView.IntroPresentation.fasterIntroduction(speakAnywherePages: noActionButtonPages)
        ] {
            controller.present(introPresentation: presentation)
            controller.markFeatureUsed()

            #expect(controller.isPresented)
            #expect(harness.defaults.bool(forKey: UserDefaultsKeys.App.hasUsedKeyVoxSpeak))

            controller.dismiss()
            #expect(controller.isPresented == false)
            #expect(harness.defaults.bool(forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakFasterIntro))
        }
    }

    @Test func speakStartingClosesASheetWithoutTheTryItPage() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        let controller = harness.makeController(isSharedModelInstalled: true)

        controller.presentHelp(hasInstalledSpeakAssets: true)
        controller.markFeatureUsed()
        #expect(controller.isPresented == false)
    }

    @Test func theForcedIntroShowsTheNewUserSheetWithTheSpeakAnywhereSteps() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        let controller = KeyVoxSpeakIntroController(
            defaults: harness.defaults,
            forcePresentation: true,
            presentationDelayNanoseconds: 0
        )

        controller.schedulePresentationIfEligible()

        #expect(controller.isPresented)
        #expect(controller.introPresentation.displayedScenes == KeyVoxSpeakSheetView.IntroPresentation.full.displayedScenes)
    }

    @Test func theForcedFasterIntroShowsTheExistingUserSheetToAnyone() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        let controller = KeyVoxSpeakIntroController(
            defaults: harness.defaults,
            forceFasterPresentation: true,
            isSharedModelInstalled: { false },
            presentationDelayNanoseconds: 0
        )

        controller.schedulePresentationIfEligible()

        #expect(controller.isPresented)
        #expect(controller.introPresentation.displayedScenes == KeyVoxSpeakSheetView.IntroPresentation.fasterIntroduction.displayedScenes)
    }

    @Test func theForcedFasterIntroComesBackOnTheNextActivationAfterItIsDismissed() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        let controller = KeyVoxSpeakIntroController(
            defaults: harness.defaults,
            forceFasterPresentation: true,
            presentationDelayNanoseconds: 0
        )
        controller.schedulePresentationIfEligible()
        controller.dismiss()
        #expect(controller.isPresented == false)

        controller.schedulePresentationIfEligible()

        #expect(controller.isPresented)
        #expect(controller.introPresentation.initialScene == .faster)
    }

    @Test func theNewUserFlagWinsWhenBothIntrosAreForced() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        let controller = KeyVoxSpeakIntroController(
            defaults: harness.defaults,
            forcePresentation: true,
            forceFasterPresentation: true,
            presentationDelayNanoseconds: 0
        )

        controller.schedulePresentationIfEligible()

        #expect(controller.introPresentation.initialScene == .a)
    }

    @Test func theFasterIntroFlagIsReadFromTheLaunchEnvironment() {
        #expect(RuntimeFlags(environment: [:]).forceKeyVoxSpeakFasterIntro == false)
        #expect(
            RuntimeFlags(
                environment: [RuntimeFlags.forceKeyVoxSpeakFasterIntroEnvironmentKey: "1"]
            ).forceKeyVoxSpeakFasterIntro
        )
        #expect(
            RuntimeFlags(
                environment: [RuntimeFlags.forceKeyVoxSpeakIntroEnvironmentKey: "1"]
            ).forceKeyVoxSpeakFasterIntro == false
        )
    }

    @Test func peopleWhoSawTheIntroButNeverUsedSpeakGetTheReinviteWithTheVoiceOnce() async throws {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakIntro)

        let controller = harness.makeReinviteController(appAge: KeyVoxSpeakReinvitePolicy.minimumAppAge)
        controller.settleOneTimeSheetAudiences()
        #expect(controller.wantsPresentationOnEligibleLaunch)
        let waitForCompletion = try #require(controller.schedulePresentationIfEligible())
        await waitForCompletion()

        let expected = KeyVoxSpeakSheetView.IntroPresentation.reinvite(hasUsedKeyVoxSpeak: false)
        #expect(controller.isPresented)
        #expect(controller.introPresentation.displayedScenes == expected.displayedScenes)
        #expect(controller.introPresentation.initialScene == .faster)

        controller.dismiss()
        #expect(controller.isReinviteEligible == false)
        #expect(controller.schedulePresentationIfEligible() == nil)
    }

    @Test func peopleWhoUsedSpeakAndRemovedItGetTheReinviteWithoutTheVoice() async throws {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakIntro)
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasUsedKeyVoxSpeak)

        let controller = harness.makeReinviteController(appAge: KeyVoxSpeakReinvitePolicy.minimumAppAge)
        controller.settleOneTimeSheetAudiences()
        let waitForCompletion = try #require(controller.schedulePresentationIfEligible())
        await waitForCompletion()

        let expected = KeyVoxSpeakSheetView.IntroPresentation.reinvite(hasUsedKeyVoxSpeak: true)
        #expect(controller.introPresentation.displayedScenes == expected.displayedScenes)
        #expect(controller.introPresentation.displayedScenes.contains(.a) == false)
    }

    @Test func peopleWhoHadKeyVoxUnderFourWeeksAtLaunchNeverGetTheReinvite() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakIntro)
        let firstLaunchAt = Date(timeIntervalSince1970: 0)
        var now = firstLaunchAt.addingTimeInterval(KeyVoxSpeakReinvitePolicy.minimumAppAge - 1)
        let controller = KeyVoxSpeakIntroController(
            defaults: harness.defaults,
            firstLaunchAt: { firstLaunchAt },
            now: { now },
            presentationDelayNanoseconds: 0
        )
        controller.settleOneTimeSheetAudiences()
        #expect(controller.isReinviteEligible == false)

        now = firstLaunchAt.addingTimeInterval(KeyVoxSpeakReinvitePolicy.minimumAppAge * 2)

        #expect(controller.isReinviteEligible == false)
        #expect(controller.schedulePresentationIfEligible() == nil)
    }

    @Test func aNewInstallNeverGetsTheReinviteAfterSeeingTheIntro() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        let firstLaunchAt = Date(timeIntervalSince1970: 0)
        var now = firstLaunchAt
        let controller = KeyVoxSpeakIntroController(
            defaults: harness.defaults,
            firstLaunchAt: { firstLaunchAt },
            now: { now },
            presentationDelayNanoseconds: 0
        )
        controller.settleOneTimeSheetAudiences()

        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakIntro)
        now = firstLaunchAt.addingTimeInterval(KeyVoxSpeakReinvitePolicy.minimumAppAge * 2)

        #expect(controller.isReinviteEligible == false)
        #expect(controller.wantsPresentationOnEligibleLaunch == false)
    }

    @Test func settingUpSpeakBeforeTheReinviteShowsKeepsItAway() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakIntro)
        var isEngineInstalled = false
        let controller = KeyVoxSpeakIntroController(
            defaults: harness.defaults,
            isSharedModelInstalled: { isEngineInstalled },
            firstLaunchAt: { Date(timeIntervalSince1970: 0) },
            now: { Date(timeIntervalSince1970: KeyVoxSpeakReinvitePolicy.minimumAppAge) },
            presentationDelayNanoseconds: 0
        )
        controller.settleOneTimeSheetAudiences()
        #expect(controller.isReinviteEligible)

        isEngineInstalled = true

        #expect(controller.isReinviteEligible == false)
        #expect(controller.isFasterIntroEligible == false)
        #expect(controller.schedulePresentationIfEligible() == nil)
    }

    @Test func theForcedReinvitesShowEachVariantToAnyone() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        let neverUsed = KeyVoxSpeakIntroController(
            defaults: harness.defaults,
            forceReinviteNeverUsedPresentation: true,
            presentationDelayNanoseconds: 0
        )
        let usedBefore = KeyVoxSpeakIntroController(
            defaults: harness.defaults,
            forceReinviteUsedBeforePresentation: true,
            presentationDelayNanoseconds: 0
        )

        neverUsed.schedulePresentationIfEligible()
        usedBefore.schedulePresentationIfEligible()

        #expect(neverUsed.introPresentation.displayedScenes == KeyVoxSpeakSheetView.IntroPresentation.reinvite(hasUsedKeyVoxSpeak: false).displayedScenes)
        #expect(usedBefore.introPresentation.displayedScenes == KeyVoxSpeakSheetView.IntroPresentation.reinvite(hasUsedKeyVoxSpeak: true).displayedScenes)
    }

    @Test func theReinviteFlagsAreReadFromTheLaunchEnvironment() {
        let none = RuntimeFlags(environment: [:])
        let neverUsed = RuntimeFlags(
            environment: [RuntimeFlags.forceKeyVoxSpeakReinviteNeverUsedEnvironmentKey: "1"]
        )
        let usedBefore = RuntimeFlags(
            environment: [RuntimeFlags.forceKeyVoxSpeakReinviteUsedBeforeEnvironmentKey: "1"]
        )

        #expect(none.forceKeyVoxSpeakReinviteNeverUsed == false)
        #expect(none.forceKeyVoxSpeakReinviteUsedBefore == false)
        #expect(neverUsed.forceKeyVoxSpeakReinviteNeverUsed)
        #expect(neverUsed.forceKeyVoxSpeakReinviteUsedBefore == false)
        #expect(usedBefore.forceKeyVoxSpeakReinviteUsedBefore)
        #expect(usedBefore.forceKeyVoxSpeakReinviteNeverUsed == false)
    }

    private func settlePresentationTask() async {
        for _ in 0..<5 {
            await Task.yield()
        }
    }
}

@MainActor
private final class KeyVoxSpeakIntroHarness {
    let defaults: UserDefaults
    private let suiteName: String

    init() {
        suiteName = "KeyVoxSpeakIntroControllerTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
    }

    func makeController(isSharedModelInstalled: Bool) -> KeyVoxSpeakIntroController {
        KeyVoxSpeakIntroController(
            defaults: defaults,
            isSharedModelInstalled: { isSharedModelInstalled },
            presentationDelayNanoseconds: 0
        )
    }

    /// A controller for someone without the Speak engine who first opened KeyVox `appAge` ago.
    func makeReinviteController(appAge: TimeInterval) -> KeyVoxSpeakIntroController {
        let firstLaunchAt = Date(timeIntervalSince1970: 0)
        return KeyVoxSpeakIntroController(
            defaults: defaults,
            isSharedModelInstalled: { false },
            firstLaunchAt: { firstLaunchAt },
            now: { firstLaunchAt.addingTimeInterval(appAge) },
            presentationDelayNanoseconds: 0
        )
    }

    func cleanup() {
        defaults.removePersistentDomain(forName: suiteName)
    }
}
