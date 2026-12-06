import AppIntents
import Foundation

/// Speak Anywhere. The bundled shortcut passes the clipboard in as text, which plays without
/// opening the app. Run without text, as shortcuts made before Speak Anywhere do, it opens the
/// app to speak the clipboard the way it always has.
struct KeyVoxSpeakShortcutIntent: AudioPlaybackIntent, ForegroundContinuableIntent {
    static let launchURL = URL(string: "keyvoxios://tts/speak-anywhere")!

    static var title: LocalizedStringResource { "Speak Anywhere" }
    static var description = IntentDescription("Reads text aloud with KeyVox Speak without opening the app.")
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }

    static var openAppWhenRun: Bool { false }

    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }

    @Parameter(title: "Text")
    var text: String?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "Speak Anywhere",
            subtitle: "Start KeyVox Speak",
            image: .init(
                named: "keyvox-circle",
                isTemplate: false,
                displayStyle: .circular
            )
        )
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let outcome = await AppServiceRegistry.shared.shortcutSpeakCoordinator.speak(text: text)
        switch outcome {
        case .playing:
            break
        case .needsApp:
            if #available(iOS 26.0, *) {
                try await continueInForeground(alwaysConfirm: false)
            } else {
                try await requestToContinueInForeground()
            }
        case .busy:
            throw KeyVoxSpeakShortcutIntentError.busy
        case .failed(let message):
            throw KeyVoxSpeakShortcutIntentError.failed(message)
        }
        return .result()
    }
}

private enum KeyVoxSpeakShortcutIntentError: LocalizedError {
    case busy
    case failed(String?)

    var errorDescription: String? {
        switch self {
        case .busy:
            String(localized: "KeyVox Speak is still starting. Try again in a moment.", comment: "Error shown by the Speak Anywhere shortcut while KeyVox is still starting an earlier request. Speak Anywhere and KeyVox Speak are brand names and stay in English.")
        case .failed(let message):
            message ?? String(localized: "KeyVox Speak couldn’t read this text aloud.", comment: "Error shown by the Speak Anywhere shortcut when KeyVox Speak can't play the text. KeyVox Speak is a brand name and stays in English.")
        }
    }
}
