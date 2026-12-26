import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct KeyVoxVibesSheetControllerTests {
    @Test func beforeVibesIsStartedTheIntroAndHelpShowTheWholeIntro() throws {
        try withDefaults { defaults in
            let controller = KeyVoxVibesSheetController(defaults: defaults)

            controller.presentIntroSheet()
            #expect(controller.sheetPresentation == .intro(.full))

            controller.presentHelpSheet()
            #expect(controller.sheetPresentation == .intro(.full))
        }
    }

    @Test func startingVibesClosesTheSheetAndIsRemembered() throws {
        try withDefaults { defaults in
            let controller = KeyVoxVibesSheetController(defaults: defaults)
            controller.presentIntroSheet()

            controller.startUsingVibes()

            #expect(controller.sheetPresentation == nil)
            #expect(controller.hasInteractedWithVibes)
            #expect(KeyVoxVibesSheetController(defaults: defaults).hasInteractedWithVibes)
        }
    }

    @Test func onceVibesIsStartedHelpShowsOnlyHowToUseItAndTheIntroStaysAway() throws {
        try withDefaults { defaults in
            let controller = KeyVoxVibesSheetController(defaults: defaults)
            controller.markVibesInteracted()

            controller.presentIntroSheet()
            #expect(controller.sheetPresentation == nil)

            controller.presentHelpSheet()
            #expect(controller.sheetPresentation == .info(.usageOnly))
        }
    }

    @Test func choosingAVibeOnTheKeyboardCountsAsStartingWhileTheAppIsRunning() throws {
        try withDefaults { defaults in
            let controller = KeyVoxVibesSheetController(defaults: defaults)
            let keyboardSettings = KeyboardAppSettingsStore(
                defaults: defaults,
                isVibesAIInstalledProvider: { true }
            )

            keyboardSettings.advanceSelectedVibe()

            controller.presentHelpSheet()
            #expect(controller.sheetPresentation == .info(.usageOnly))
        }
    }

    @Test func tappingVibesOnTheKeyboardWithoutTheModelKeepsTheIntro() throws {
        try withDefaults { defaults in
            let controller = KeyVoxVibesSheetController(defaults: defaults)
            let keyboardSettings = KeyboardAppSettingsStore(
                defaults: defaults,
                isVibesAIInstalledProvider: { false }
            )

            keyboardSettings.advanceSelectedVibe()

            controller.presentHelpSheet()
            #expect(controller.sheetPresentation == .intro(.full))
        }
    }

    @Test(arguments: [true, false])
    func modelSetupOpensOnTheDownloadPage(hasInteractedWithVibes: Bool) throws {
        try withDefaults { defaults in
            let controller = KeyVoxVibesSheetController(defaults: defaults)
            if hasInteractedWithVibes {
                controller.markVibesInteracted()
            }

            controller.presentModelSetupSheet()

            #expect(controller.sheetPresentation == .intro(.modelSetup))
        }
    }

    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suiteName = "KeyVoxVibesSheetControllerTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        try body(defaults)
    }
}
