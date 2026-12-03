import AppIntents
import Foundation

/// Speak Anywhere. The bundled shortcut passes the clipboard in as text, which plays without
/// opening the app. Run without text, as shortcuts made before Speak Anywhere do, it opens the
/// app to speak the clipboard the way it always has.
struct KeyVoxSpeakShortcutIntent: AudioPlaybackIntent, ForegroundContinuableIntent {
    static let launchURL = URL(string: "keyvoxios://tts/start")!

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
        // Before iOS 26 only a request to continue in the app can bring it to the front, so the
        // app plays every request there.
        let canRunWithoutApp: Bool
        if #available(iOS 26.0, *) {
            canRunWithoutApp = true
        } else {
            canRunWithoutApp = false
        }

        let outcome = await AppServiceRegistry.shared.shortcutSpeakCoordinator.speak(
            text: text,
            canRunWithoutApp: canRunWithoutApp
        )
        if outcome == .needsApp {
            if #available(iOS 26.0, *) {
                try await continueInForeground(alwaysConfirm: false)
            } else {
                try await requestToContinueInForeground()
            }
        }
        return .result()
    }
}
