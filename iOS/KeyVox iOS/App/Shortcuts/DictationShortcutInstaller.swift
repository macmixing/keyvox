import Foundation

@MainActor
enum DictationShortcutInstaller {
    static func openInstallation() async throws {
        do {
            try await BundledShortcutInstaller.openInstallation(ofShortcutNamed: "Toggle KeyVox Dictation")
        } catch let failure as BundledShortcutInstallationFailure {
            throw DictationShortcutInstallationError(failure)
        }
    }
}

private enum DictationShortcutInstallationError: LocalizedError {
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
            String(localized: "The KeyVox dictation shortcut is missing from this build.", comment: "Error shown on the dictation shortcut setup screen when the bundled shortcut file is missing. KeyVox is a brand name and stays in English.")
        case .shortcutsAppUnavailable:
            String(localized: "Install the Shortcuts app from the App Store, then try adding the KeyVox dictation shortcut again.", comment: "Error shown on the dictation shortcut setup screen when the Shortcuts app is not installed. Use Apple's official names for the Shortcuts app and the App Store in this language. KeyVox is a brand name and stays in English.")
        case .unableToOpenShortcut:
            String(localized: "The KeyVox dictation shortcut could not be opened.", comment: "Error shown on the dictation shortcut setup screen when the shortcut could not be opened for installation. KeyVox is a brand name and stays in English.")
        }
    }
}
