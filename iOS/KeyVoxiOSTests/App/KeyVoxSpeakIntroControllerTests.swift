import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct KeyVoxSpeakIntroControllerTests {
    @Test func newPeopleGetTheFullIntroEvenWithTheEngineInstalled() async {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }

        let controller = harness.makeController(isSharedModelInstalled: true)
        controller.schedulePresentationIfEligible()
        await settlePresentationTask()

        #expect(controller.isPresented)
        #expect(controller.introPresentation.displayedScenes == KeyVoxSpeakSheetView.IntroPresentation.full.displayedScenes)
    }

    @Test func existingPeopleWithTheEngineGetTheFasterIntroOnce() async {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakIntro)
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasUsedKeyVoxSpeak)

        let controller = harness.makeController(isSharedModelInstalled: true)
        #expect(controller.wantsPresentationOnEligibleLaunch)
        controller.schedulePresentationIfEligible()
        await settlePresentationTask()

        #expect(controller.isPresented)
        #expect(controller.introPresentation.displayedScenes == KeyVoxSpeakSheetView.IntroPresentation.fasterIntroduction.displayedScenes)

        controller.dismiss()
        #expect(harness.defaults.bool(forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakFasterIntro))
        #expect(controller.isFasterIntroEligible == false)

        controller.schedulePresentationIfEligible()
        await settlePresentationTask()

        #expect(controller.isPresented == false)
    }

    @Test func existingPeopleWithoutTheEngineDoNotGetTheFasterIntro() async {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }
        harness.defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakIntro)

        let controller = harness.makeController(isSharedModelInstalled: false)
        controller.schedulePresentationIfEligible()
        await settlePresentationTask()

        #expect(controller.isPresented == false)
        #expect(controller.wantsPresentationOnEligibleLaunch == false)
    }

    @Test func finishingAnIntroWithThePastePageMarksTheFasterIntroSeen() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }

        let controller = harness.makeController(isSharedModelInstalled: true)
        controller.present(introPresentation: .full)
        controller.dismiss()

        #expect(harness.defaults.bool(forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakFasterIntro))
        #expect(controller.isFasterIntroEligible == false)
    }

    @Test func helpWithoutThePastePageLeavesTheFasterIntroUnseen() {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }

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

    @Test func fasterIntroWaitsForTheDeferredFullIntro() async {
        let harness = KeyVoxSpeakIntroHarness()
        defer { harness.cleanup() }

        let controller = harness.makeController(isSharedModelInstalled: true)
        controller.markDeferredUntilNextEligibleLaunch()
        controller.schedulePresentationIfEligible()
        await settlePresentationTask()

        #expect(controller.isPresented == false)
        #expect(controller.isFasterIntroEligible == false)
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
