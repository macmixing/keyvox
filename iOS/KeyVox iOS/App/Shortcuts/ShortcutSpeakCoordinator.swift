import Combine
import Foundation

enum ShortcutSpeakOutcome: Equatable {
    /// Speak started playing without the app.
    case playing
    /// The request was handed to the app, which has to come to the front to finish it.
    case needsApp
    /// Another Speak or dictation command is still starting, so this request was not started.
    case busy
    /// Speak started this request without the app but it stopped before it played, with Speak's
    /// own error when it reported one.
    case failed(String?)
}

/// What Speak is doing, read while the shortcut waits for its request to play.
struct ShortcutSpeakPlayback: Equatable {
    var activeRequestID: UUID?
    /// Text and voice of the active request. Speak replays the last audio it can replay under
    /// that earlier request, so a request for the same text and voice plays as that one.
    var activeRequestText: String?
    var activeRequestVoiceID: String?
    var state: KeyVoxTTSState
    var errorMessage: String?

    func isReplaying(_ request: KeyVoxTTSRequest) -> Bool {
        activeRequestID != request.id
            && activeRequestText == request.trimmedText
            && activeRequestVoiceID == request.voiceID
            && state == .playing
    }
}

/// Runs the Speak Anywhere shortcut action. Text passed in plays without the app. Without text,
/// the app reads the clipboard,
/// which it can only do in front, so the action hands off to the app as it always has. A Speak
/// that can't start yet, such as one that needs unlocking, also goes to the app, which shows why.
@MainActor
final class ShortcutSpeakCoordinator: ObservableObject {
    private static let playbackStartTimeout: Duration = .seconds(30)
    private static let pollInterval: Duration = .milliseconds(100)

    /// How many runs of the action have led to Speak playing since launch, with or without the
    /// app, so a screen that asks someone to try the shortcut can tell when it worked.
    @Published private(set) var playedRunCount = 0
    /// Waits for the app to play the latest run handed to it.
    private(set) var handedOffRunWatch: Task<Void, Never>?

    private let canStartNewSpeak: @MainActor () -> Bool
    private let isStartingCommand: @MainActor () -> Bool
    private let voiceID: @MainActor () -> String
    private let startSpeaking: @MainActor (KeyVoxTTSRequest) -> Void
    private let handOffToApp: @MainActor (KeyVoxTTSRequest?) -> Void
    private let playback: @MainActor () -> ShortcutSpeakPlayback
    private let sleep: @MainActor (Duration) async -> Void

    init(
        canStartNewSpeak: @escaping @MainActor () -> Bool,
        isStartingCommand: @escaping @MainActor () -> Bool,
        voiceID: @escaping @MainActor () -> String,
        startSpeaking: @escaping @MainActor (KeyVoxTTSRequest) -> Void,
        handOffToApp: @escaping @MainActor (KeyVoxTTSRequest?) -> Void,
        playback: @escaping @MainActor () -> ShortcutSpeakPlayback,
        sleep: @escaping @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.canStartNewSpeak = canStartNewSpeak
        self.isStartingCommand = isStartingCommand
        self.voiceID = voiceID
        self.startSpeaking = startSpeaking
        self.handOffToApp = handOffToApp
        self.playback = playback
        self.sleep = sleep
    }

    func speak(text: String?) async -> ShortcutSpeakOutcome {
        // The app drops any start made while another command is starting, so a run is busy
        // before it is handed over too; a dropped hand-off would otherwise count the earlier
        // command's playback as its own.
        guard isStartingCommand() == false else { return .busy }

        let trimmedText = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedText.isEmpty == false else {
            handOffToApp(nil)
            countHandedOffRunOncePlaying()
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
        guard canStartNewSpeak() else {
            handOffToApp(request)
            countHandedOffRunOncePlaying()
            return .needsApp
        }

        startSpeaking(request)
        let outcome = await waitForPlaybackStart(of: request)
        if outcome == .playing {
            playedRunCount += 1
        }
        return outcome
    }

    /// The action has to return for the app to come to the front, so a run handed to the app is
    /// watched from here: it counts once Speak starts playing something it was not already
    /// playing when the run was handed over. A run the app cannot play never counts.
    private func countHandedOffRunOncePlaying() {
        let playbackAtHandOff = playback()
        handedOffRunWatch?.cancel()
        handedOffRunWatch = Task { @MainActor [weak self] in
            var waited: Duration = .zero
            var hasLeftPlaybackAtHandOff = playbackAtHandOff.state != .playing
            while waited < Self.playbackStartTimeout, Task.isCancelled == false {
                guard let self else { return }
                let current = playback()
                if current.state != .playing || current.activeRequestID != playbackAtHandOff.activeRequestID {
                    hasLeftPlaybackAtHandOff = true
                }
                if hasLeftPlaybackAtHandOff, current.state == .playing {
                    playedRunCount += 1
                    return
                }
                await sleep(Self.pollInterval)
                waited += Self.pollInterval
            }
        }
    }

    /// An audio playback action has to stay running until its audio plays, or the system ends
    /// the app before Speak gets there. Only this request's own state counts, including a replay
    /// of the same text and voice, so playback of another request is never taken for it.
    private func waitForPlaybackStart(of request: KeyVoxTTSRequest) async -> ShortcutSpeakOutcome {
        var waited: Duration = .zero
        while waited < Self.playbackStartTimeout {
            let current = playback()
            if current.isReplaying(request) {
                return .playing
            }
            if current.activeRequestID == request.id {
                switch current.state {
                case .playing, .finished:
                    return .playing
                case .error:
                    return .failed(current.errorMessage)
                case .idle, .preparing, .generating:
                    break
                }
            }
            await sleep(Self.pollInterval)
            waited += Self.pollInterval
        }
        return .failed(nil)
    }
}
