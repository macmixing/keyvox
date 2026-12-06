import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct SpeakClipboardReaderTests {
    @Test func textCopiedWhileKeyVoxWasAwayCountsAsAnotherApps() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        let reader = harness.makeReader()

        reader.handleAppDidBecomeActive()
        reader.handleAppDidEnterBackground()
        harness.pasteboard.copy("elsewhere")
        reader.handleAppDidBecomeActive()

        #expect(reader.readText() == "elsewhere")
        #expect(harness.readsFromAnotherApp == 1)
    }

    @Test func textCopiedBeforeLaunchCountsAsAnotherApps() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        harness.pasteboard.copy("elsewhere")
        let reader = harness.makeReader()

        reader.handleAppDidEnterBackground()
        reader.handleAppDidBecomeActive()

        #expect(reader.readText() == "elsewhere")
        #expect(harness.readsFromAnotherApp == 1)
    }

    @Test func textCopiedInKeyVoxDoesNotCount() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        harness.pasteboard.copy("elsewhere")
        let reader = harness.makeReader()

        reader.handleAppDidBecomeActive()
        harness.pasteboard.copy("in KeyVox")

        #expect(reader.readText() == "in KeyVox")
        #expect(harness.readsFromAnotherApp == 0)
    }

    @Test func textKeyVoxCopiedBeforeItClosedDoesNotCountOnTheNextLaunch() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        let firstLaunch = harness.makeReader()
        firstLaunch.handleAppDidBecomeActive()
        harness.pasteboard.copy("in KeyVox")
        firstLaunch.handleAppDidEnterBackground()

        let nextLaunch = harness.makeReader()
        nextLaunch.handleAppDidBecomeActive()

        #expect(nextLaunch.readText() == "in KeyVox")
        #expect(harness.readsFromAnotherApp == 0)
    }

    @Test func textCopiedInAnotherAppStillCountsAfterKeyVoxReopens() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        harness.pasteboard.copy("elsewhere")
        let firstLaunch = harness.makeReader()
        firstLaunch.handleAppDidBecomeActive()
        firstLaunch.handleAppDidEnterBackground()

        let nextLaunch = harness.makeReader()
        nextLaunch.handleAppDidBecomeActive()

        #expect(nextLaunch.readText() == "elsewhere")
        #expect(harness.readsFromAnotherApp == 1)
    }

    @Test func aReadBeforeTheActivationStillSeesTextCopiedWhileAway() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        let reader = harness.makeReader()
        reader.handleAppDidBecomeActive()
        reader.handleAppDidEnterBackground()
        harness.pasteboard.copy("elsewhere")

        #expect(reader.readText() == "elsewhere")
        reader.handleAppDidBecomeActive()
        #expect(reader.readText() == "elsewhere")
        #expect(harness.readsFromAnotherApp == 2)
    }

    @Test func aClipboardWithoutTextDoesNotCount() {
        let harness = SpeakClipboardReaderHarness()
        defer { harness.cleanup() }
        harness.pasteboard.changeCount += 1
        let reader = harness.makeReader()

        reader.handleAppDidBecomeActive()

        #expect(reader.readText() == nil)
        #expect(harness.readsFromAnotherApp == 0)
    }
}

@MainActor
private final class SpeakClipboardReaderHarness {
    let pasteboard = FakeSpeakClipboardPasteboard()
    let defaults: UserDefaults
    private(set) var readsFromAnotherApp = 0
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
            onReadTextCopiedInAnotherApp: { [weak self] in
                self?.readsFromAnotherApp += 1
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
    var string: String?

    var hasStrings: Bool {
        string != nil
    }

    func copy(_ text: String) {
        string = text
        changeCount += 1
    }
}
