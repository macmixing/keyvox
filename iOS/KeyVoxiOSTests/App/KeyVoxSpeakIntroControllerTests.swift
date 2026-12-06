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

    @Test func helpPresentationsAlwaysEndOnThePastePage() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }

        let controller = harness.makeController(isSharedModelInstalled: true)
        for hasInstalledSpeakAssets in [false, true] {
            controller.presentHelp(hasInstalledSpeakAssets: hasInstalledSpeakAssets)
            #expect(controller.introPresentation.displayedScenes.last == .paste)
        }
    }

    @Test func thePasteSetupShowsOnceTheNextTimeKeyVoxOpensAfterSpeakReadsTextFromAnotherApp() async {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        let controller = harness.makeController(isSharedModelInstalled: true)

        controller.markPasteSetupDue()
        controller.schedulePasteSetupPresentation(isShowingOnboarding: false, isShowingReturnToHost: false)
        await settlePresentationTask()
        #expect(controller.isPresented == false)

        controller.handleAppDidEnterBackground()
        controller.schedulePasteSetupPresentation(isShowingOnboarding: false, isShowingReturnToHost: false)
        await settlePresentationTask()
        #expect(controller.isPresented)
        #expect(controller.introPresentation.displayedScenes == KeyVoxSpeakSheetView.IntroPresentation.pasteSetup.displayedScenes)

        controller.dismiss()
        controller.markPasteSetupDue()
        controller.handleAppDidEnterBackground()
        controller.schedulePasteSetupPresentation(isShowingOnboarding: false, isShowingReturnToHost: false)
        await settlePresentationTask()
        #expect(controller.isPresented == false)
    }

    @Test func thePasteSetupWaitsWhileOnboardingOrTheReturnToHostScreenShows() async {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        let controller = harness.makeController(isSharedModelInstalled: true)
        controller.markPasteSetupDue()
        controller.handleAppDidEnterBackground()

        controller.schedulePasteSetupPresentation(isShowingOnboarding: true, isShowingReturnToHost: false)
        controller.schedulePasteSetupPresentation(isShowingOnboarding: false, isShowingReturnToHost: true)
        await settlePresentationTask()
        #expect(controller.isPresented == false)

        controller.schedulePasteSetupPresentation(isShowingOnboarding: false, isShowingReturnToHost: false)
        await settlePresentationTask()
        #expect(controller.isPresented)
    }

    @Test func thePasteSetupWaitsForSpeaksCheckmark() async {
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

        controller.schedulePasteSetupPresentation(isShowingOnboarding: false, isShowingReturnToHost: false)
        await settlePresentationTask()
        #expect(controller.isPresented == false)

        isSpeakWaitingForCheckmark = false
        await settlePresentationTask()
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

    func cleanup() {
        defaults.removePersistentDomain(forName: suiteName)
    }
}
