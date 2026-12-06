import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct SpeakClipboardReaderTests {
    @Test func textCopiedWhileKeyVoxWasAwayCountsAsAnotherApps() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        harness.pasteboard.readDuration = SpeakClipboardReaderHarness.pastePromptAnswerDuration
        let reader = harness.makeReader()

        reader.handleAppDidBecomeActive()
        reader.handleAppDidEnterBackground()
        harness.pasteboard.copy("elsewhere")
        reader.handleAppDidBecomeActive()

        #expect(reader.readText() == "elsewhere")
        #expect(harness.pastePromptsShown == 1)
    }

    @Test func textCopiedBeforeLaunchCountsAsAnotherApps() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        harness.pasteboard.readDuration = SpeakClipboardReaderHarness.pastePromptAnswerDuration
        harness.pasteboard.copy("elsewhere")
        let reader = harness.makeReader()

        reader.handleAppDidEnterBackground()
        reader.handleAppDidBecomeActive()

        #expect(reader.readText() == "elsewhere")
        #expect(harness.pastePromptsShown == 1)
    }

    @Test func textCopiedInKeyVoxDoesNotCount() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        harness.pasteboard.readDuration = SpeakClipboardReaderHarness.pastePromptAnswerDuration
        harness.pasteboard.copy("elsewhere")
        let reader = harness.makeReader()

        reader.handleAppDidBecomeActive()
        harness.pasteboard.copy("in KeyVox")

        #expect(reader.readText() == "in KeyVox")
        #expect(harness.pastePromptsShown == 0)
    }

    @Test func textKeyVoxCopiedBeforeItClosedDoesNotCountOnTheNextLaunch() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        harness.pasteboard.readDuration = SpeakClipboardReaderHarness.pastePromptAnswerDuration
        let firstLaunch = harness.makeReader()
        firstLaunch.handleAppDidBecomeActive()
        harness.pasteboard.copy("in KeyVox")
        firstLaunch.handleAppDidEnterBackground()

        let nextLaunch = harness.makeReader()
        nextLaunch.handleAppDidBecomeActive()

        #expect(nextLaunch.readText() == "in KeyVox")
        #expect(harness.pastePromptsShown == 0)
    }

    @Test func textCopiedInAnotherAppStillCountsAfterKeyVoxReopens() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        harness.pasteboard.readDuration = SpeakClipboardReaderHarness.pastePromptAnswerDuration
        harness.pasteboard.copy("elsewhere")
        let firstLaunch = harness.makeReader()
        firstLaunch.handleAppDidBecomeActive()
        firstLaunch.handleAppDidEnterBackground()

        let nextLaunch = harness.makeReader()
        nextLaunch.handleAppDidBecomeActive()

        #expect(nextLaunch.readText() == "elsewhere")
        #expect(harness.pastePromptsShown == 1)
    }

    @Test func aReadBeforeTheActivationStillSeesTextCopiedWhileAway() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        harness.pasteboard.readDuration = SpeakClipboardReaderHarness.pastePromptAnswerDuration
        let reader = harness.makeReader()
        reader.handleAppDidBecomeActive()
        reader.handleAppDidEnterBackground()
        harness.pasteboard.copy("elsewhere")

        #expect(reader.readText() == "elsewhere")
        reader.handleAppDidBecomeActive()
        #expect(reader.readText() == "elsewhere")
        #expect(harness.pastePromptsShown == 2)
    }

    @Test func textCopiedInAnotherAppReadWithoutThePastePromptDoesNotCount() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        harness.pasteboard.readDuration = SpeakClipboardReaderHarness.readDurationWithoutPastePrompt
        let reader = harness.makeReader()

        reader.handleAppDidBecomeActive()
        reader.handleAppDidEnterBackground()
        harness.pasteboard.copy("elsewhere")
        reader.handleAppDidBecomeActive()

        #expect(reader.readText() == "elsewhere")
        #expect(harness.pastePromptsShown == 0)
    }

    @Test func textCopiedInAnotherAppDeniedAtThePastePromptStillCounts() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        harness.pasteboard.readDuration = SpeakClipboardReaderHarness.pastePromptAnswerDuration
        let reader = harness.makeReader()

        reader.handleAppDidBecomeActive()
        reader.handleAppDidEnterBackground()
        harness.pasteboard.copy("elsewhere")
        harness.pasteboard.deniesPaste = true
        reader.handleAppDidBecomeActive()

        #expect(reader.readText() == nil)
        #expect(harness.pastePromptsShown == 1)
    }

    @Test func aClipboardWithoutTextDoesNotCount() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        harness.pasteboard.readDuration = SpeakClipboardReaderHarness.pastePromptAnswerDuration
        harness.pasteboard.changeCount += 1
        let reader = harness.makeReader()

        reader.handleAppDidBecomeActive()

        #expect(reader.readText() == nil)
        #expect(harness.pastePromptsShown == 0)
    }
}

@MainActor
private final class SpeakClipboardReaderHarness {
    /// A read iOS holds while the person answers its paste pop-up.
    static let pastePromptAnswerDuration = SpeakClipboardReader.pastePromptMinimumReadDuration * 4
    /// A read that returns without the pop-up.
    static let readDurationWithoutPastePrompt = SpeakClipboardReader.pastePromptMinimumReadDuration / 50

    let pasteboard = FakeSpeakClipboardPasteboard()
    let defaults: UserDefaults
    private(set) var pastePromptsShown = 0
    private let suiteName: String

    init() {
        suiteName = "SpeakClipboardReaderTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
    }

    func makeReader() -> SpeakClipboardReader {
        SpeakClipboardReader(
            pasteboard: pasteboard,
            defaults: defaults,
            uptime: { [pasteboard] in pasteboard.uptime },
            onPastePromptShown: { [weak self] in
                self?.pastePromptsShown += 1
            }
        )
    }

    func cleanup() {
        defaults.removePersistentDomain(forName: suiteName)
    }
}

@MainActor
private final class FakeSpeakClipboardPasteboard: SpeakClipboardPasteboard {
    var changeCount = 0
    var uptime: TimeInterval = 0
    var readDuration: TimeInterval = 0
    /// Whether the read is answered with Don't Allow, which returns no text while the clipboard has some.
    var deniesPaste = false
    private var storedString: String?

    /// Reading the text takes `readDuration`, the way iOS holds a read while its paste pop-up shows.
    var string: String? {
        uptime += readDuration
        return deniesPaste ? nil : storedString
    }

    var hasStrings: Bool {
        storedString != nil
    }

    func copy(_ text: String) {
        storedString = text
        changeCount += 1
    }
}
