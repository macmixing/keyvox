import Combine
import Foundation

/// The Speak Anywhere shortcut steps' two actions, and whether each has been asked for while
/// the steps are open.
@MainActor
final class SpeakAnywhereSetupController: ObservableObject {
    @Published private(set) var hasRequestedShortcutInstallation = false
    @Published private(set) var hasRequestedSettings = false
    @Published var errorMessage: String?

    private let installShortcut: @MainActor () async throws -> Void
    private let openSettings: @MainActor () async -> Bool

    init(
        installShortcut: @escaping @MainActor () async throws -> Void = SpeakAnywhereShortcutInstaller.openInstallation,
        openSettings: @escaping @MainActor () async -> Bool = DictationShortcutSettingsOpener.open
    ) {
        self.installShortcut = installShortcut
        self.openSettings = openSettings
    }

    func addShortcut() async {
        hasRequestedShortcutInstallation = true
        do {
            try await installShortcut()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func openActionButtonSettings() async {
        hasRequestedSettings = true
        guard await openSettings() else {
            errorMessage = String(localized: "The Settings app could not be opened.", comment: "Error message in the Speak Anywhere shortcut setup when the Settings app could not be opened. Use Apple's official name for Settings in this language.")
            return
        }
    }
}
