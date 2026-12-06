import Foundation

/// Reads the clipboard for Speak and tells when iOS asked to paste during that read. iOS asks
/// only when KeyVox reads text copied in another app while Paste from Other Apps is set to Ask,
/// and only after iOS has asked does KeyVox's page in Settings show Paste from Other Apps.
/// Text copied while KeyVox was away came from another app; anything copied since KeyVox came
/// back, its own Copy buttons included, did not.
@MainActor
final class SpeakClipboardReader {
    /// iOS holds the read until the person answers its paste pop-up, while a read without the
    /// pop-up returns in milliseconds. A read of text copied in another app that lasts at least
    /// this long had the pop-up; nobody can read it and answer it faster.
    static let pastePromptMinimumReadDuration: TimeInterval = 0.5

    private let pasteboard: SpeakClipboardPasteboard
    private let defaults: UserDefaults
    private let uptime: @MainActor () -> TimeInterval
    private let onPastePromptShown: @MainActor () -> Void
    /// Whether KeyVox has checked the clipboard since it last came back. A read can come
    /// before the activation that brings KeyVox back, so whichever comes first checks.
    private var hasCheckedSinceReturning = false

    init(
        pasteboard: SpeakClipboardPasteboard,
        defaults: UserDefaults,
        uptime: @escaping @MainActor () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        onPastePromptShown: @escaping @MainActor () -> Void
    ) {
        self.pasteboard = pasteboard
        self.defaults = defaults
        self.uptime = uptime
        self.onPastePromptShown = onPastePromptShown
    }

    /// Kept across launches, so a copy KeyVox made before it was closed still counts as its own.
    /// Nothing can be copied in KeyVox before it has come back once, so leaving before then
    /// records nothing.
    func handleAppDidEnterBackground() {
        guard hasCheckedSinceReturning else { return }
        hasCheckedSinceReturning = false
        defaults.set(pasteboard.changeCount, forKey: UserDefaultsKeys.App.speakClipboardChangeCountWhenLeft)
    }

    func handleAppDidBecomeActive() {
        checkClipboardSinceReturningIfNeeded()
    }

    func readText() -> String? {
        checkClipboardSinceReturningIfNeeded()
        let isTextCopiedInAnotherApp = pasteboard.hasStrings
            && pasteboard.changeCount == changeCountCopiedInAnotherApp

        let readStart = uptime()
        let text = pasteboard.string
        let readDuration = uptime() - readStart

        if isTextCopiedInAnotherApp, readDuration >= Self.pastePromptMinimumReadDuration {
            onPastePromptShown()
        }

        return text
    }

    private func checkClipboardSinceReturningIfNeeded() {
        guard hasCheckedSinceReturning == false else { return }
        hasCheckedSinceReturning = true
        let changeCount = pasteboard.changeCount
        let changeCountWhenLeft = defaults.object(forKey: UserDefaultsKeys.App.speakClipboardChangeCountWhenLeft) as? Int
        guard changeCount != changeCountWhenLeft else { return }
        defaults.set(changeCount, forKey: UserDefaultsKeys.App.speakClipboardChangeCountCopiedInAnotherApp)
    }

    /// The clipboard's change count when its contents last changed while KeyVox was away, kept
    /// across launches, so text copied in another app still counts after KeyVox reopens.
    private var changeCountCopiedInAnotherApp: Int? {
        defaults.object(forKey: UserDefaultsKeys.App.speakClipboardChangeCountCopiedInAnotherApp) as? Int
    }
}
