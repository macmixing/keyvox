import Foundation

enum ShortcutSpeakOutcome: Equatable {
    /// Speak started playing without the app.
    case playing
    /// The request was handed to the app, which has to come to the front to finish it.
    case needsApp
    /// Speak started without the app but stopped before it played.
    case failed
}

/// Runs the Speak Anywhere shortcut action. Text passed in plays without the app where the
/// system lets the action stay in the background. Without text, the app reads the clipboard,
/// which it can only do in front, so the action hands off to the app as it always has. A Speak
/// that can't start yet, such as one that needs unlocking, also goes to the app, which shows why.
@MainActor
final class ShortcutSpeakCoordinator {
    private static let playbackStartTimeout: Duration = .seconds(30)
    private static let pollInterval: Duration = .milliseconds(100)

    private let canStartNewSpeak: @MainActor () -> Bool
    private let voiceID: @MainActor () -> String
    private let startSpeaking: @MainActor (KeyVoxTTSRequest) -> Void
    private let handOffToApp: @MainActor (KeyVoxTTSRequest?) -> Void
    private let playbackState: @MainActor () -> KeyVoxTTSState
    private let sleep: @MainActor (Duration) async -> Void

    init(
        canStartNewSpeak: @escaping @MainActor () -> Bool,
        voiceID: @escaping @MainActor () -> String,
        startSpeaking: @escaping @MainActor (KeyVoxTTSRequest) -> Void,
        handOffToApp: @escaping @MainActor (KeyVoxTTSRequest?) -> Void,
        playbackState: @escaping @MainActor () -> KeyVoxTTSState,
        sleep: @escaping @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.canStartNewSpeak = canStartNewSpeak
        self.voiceID = voiceID
        self.startSpeaking = startSpeaking
        self.handOffToApp = handOffToApp
        self.playbackState = playbackState
        self.sleep = sleep
    }

    func speak(text: String?, canRunWithoutApp: Bool) async -> ShortcutSpeakOutcome {
        let trimmedText = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedText.isEmpty == false else {
            handOffToApp(nil)
            return .needsApp
        }

        let request = KeyVoxTTSRequest(
            id: UUID(),
            text: trimmedText,
            createdAt: Date().timeIntervalSince1970,
            sourceSurface: .app,
            voiceID: voiceID(),
            kind: .speakClipboardText
        )
        guard canRunWithoutApp, canStartNewSpeak() else {
            handOffToApp(request)
            return .needsApp
        }

        let stateBeforeStart = playbackState()
        startSpeaking(request)
        return await waitForPlaybackStart(after: stateBeforeStart)
    }

    /// An audio playback action has to stay running until its audio plays, or the system ends
    /// the app before Speak gets there. Speak that was already playing or had just finished
    /// says nothing about this request until its state moves on.
    private func waitForPlaybackStart(after stateBeforeStart: KeyVoxTTSState) async -> ShortcutSpeakOutcome {
        var waited: Duration = .zero
        var hasStateMoved = false
        while waited < Self.playbackStartTimeout {
            let state = playbackState()
            if state != stateBeforeStart { hasStateMoved = true }
            if hasStateMoved {
                switch state {
                case .playing:
                    return .playing
                case .error, .finished:
                    return .failed
                case .idle, .preparing, .generating:
                    break
                }
            }
            await sleep(Self.pollInterval)
            waited += Self.pollInterval
        }
        return .failed
    }
}
