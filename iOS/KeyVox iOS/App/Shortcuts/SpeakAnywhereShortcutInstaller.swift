import Foundation

@MainActor
enum SpeakAnywhereShortcutInstaller {
    static func openInstallation() async throws {
        do {
            try await BundledShortcutInstaller.openInstallation(ofShortcutNamed: "Speak Anywhere")
        } catch let failure as BundledShortcutInstallationFailure {
            throw SpeakAnywhereShortcutInstallationError(failure)
        }
    }
}

private enum SpeakAnywhereShortcutInstallationError: LocalizedError {
    case missingBundledShortcut
    case unableToOpenShortcut
    case shortcutsAppUnavailable

    init(_ failure: BundledShortcutInstallationFailure) {
        switch failure {
        case .missingBundledShortcut:
            self = .missingBundledShortcut
        case .unableToOpenShortcut:
            self = .unableToOpenShortcut
        case .shortcutsAppUnavailable:
            self = .shortcutsAppUnavailable
        }
    }

    var errorDescription: String? {
        switch self {
        case .missingBundledShortcut:
            String(localized: "The Speak Anywhere shortcut is missing from this build.", comment: "Error shown in the Speak Anywhere shortcut setup when the bundled shortcut file is missing. Speak Anywhere is a brand name and stays in English.")
        case .shortcutsAppUnavailable:
            String(localized: "Install the Shortcuts app from the App Store, then try adding the Speak Anywhere shortcut again.", comment: "Error shown in the Speak Anywhere shortcut setup when the Shortcuts app is not installed. Use Apple's official names for the Shortcuts app and the App Store in this language. Speak Anywhere is a brand name and stays in English.")
        case .unableToOpenShortcut:
            String(localized: "The Speak Anywhere shortcut could not be opened.", comment: "Error shown in the Speak Anywhere shortcut setup when the shortcut could not be opened for installation. Speak Anywhere is a brand name and stays in English.")
        }
    }
}
