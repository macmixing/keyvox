import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct SpeakAnywhereSetupControllerTests {
    @Test func addingTheShortcutIsRememberedAndInstallsIt() async {
        var installCount = 0
        let controller = SpeakAnywhereSetupController(
            installShortcut: { installCount += 1 },
            openSettings: { true }
        )
        #expect(controller.hasRequestedShortcutInstallation == false)

        await controller.addShortcut()

        #expect(installCount == 1)
        #expect(controller.hasRequestedShortcutInstallation)
        #expect(controller.hasRequestedSettings == false)
        #expect(controller.errorMessage == nil)
    }

    @Test func aFailedInstallationReportsItsOwnError() async {
        let controller = SpeakAnywhereSetupController(
            installShortcut: { throw InstallationFailure() },
            openSettings: { true }
        )

        await controller.addShortcut()

        #expect(controller.hasRequestedShortcutInstallation)
        #expect(controller.errorMessage == InstallationFailure().localizedDescription)
    }

    @Test func openingSettingsIsRemembered() async {
        var openCount = 0
        let controller = SpeakAnywhereSetupController(
            installShortcut: {},
            openSettings: {
                openCount += 1
                return true
            }
        )

        await controller.openActionButtonSettings()

        #expect(openCount == 1)
        #expect(controller.hasRequestedSettings)
        #expect(controller.hasRequestedShortcutInstallation == false)
        #expect(controller.errorMessage == nil)
    }

    @Test func settingsThatCannotOpenReportAnError() async {
        let controller = SpeakAnywhereSetupController(
            installShortcut: {},
            openSettings: { false }
        )

        await controller.openActionButtonSettings()

        #expect(controller.hasRequestedSettings)
        #expect(controller.errorMessage != nil)
    }
}

private struct InstallationFailure: LocalizedError {
    var errorDescription: String? { "The shortcut could not be added." }
}
