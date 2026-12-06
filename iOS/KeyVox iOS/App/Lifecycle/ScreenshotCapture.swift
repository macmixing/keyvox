import Foundation
import UIKit

/// Launch-only fixtures for the English App Store captures on the screenshot branch.
enum ScreenshotCapture {
    static var home: Bool { UserDefaults.standard.bool(forKey: "ScreenshotHome") }
    static var speakPlaying: Bool { UserDefaults.standard.bool(forKey: "ScreenshotSpeakPlaying") }
    static var speakComposed: Bool { UserDefaults.standard.bool(forKey: "ScreenshotSpeakComposed") }
    static var reader: Bool { UserDefaults.standard.bool(forKey: "ScreenshotReader") }
    static var toolbar: Bool { UserDefaults.standard.bool(forKey: "ScreenshotToolbar") }
    static var raisedReaderDock: Bool {
        reader && UserDefaults.standard.bool(forKey: "ScreenshotReaderRaisedDock")
    }

    /// The fraction of the portrait screen to leave below the dock for the card fade.
    @MainActor
    static var readerBottomClearance: CGFloat {
        UIDevice.current.userInterfaceIdiom == .pad ? 0.38 : 0.33
    }

    static var showsHomeSamples: Bool { home || speakPlaying }

    static let weeklyWords = 60_876
    static let latestTranscription = """
    Tell John to pick up a couple of things on the way home:

    1. Pasta
    2. Red gravy
    """
    static let speakTranscript = "KeyVox Speak lets you turn copied text into natural spoken audio, fully on-device, with no accounts, or subscriptions. Try it today!"
    static let readerTranscript = """
    Great words deserve to be experienced your way.

    Read along as KeyVox brings them to life, with voices that sound natural and a reading experience that feels entirely your own. Choose your favorite font, adjust the spacing, and find the perfect look for every moment.
    """

    static var playbackTranscript: String? {
        if reader { return readerTranscript }
        if speakPlaying { return speakTranscript }
        return nil
    }

    static let playbackElapsed = 4.0
    static let playbackDuration = 9.0

    @MainActor
    static func makeReaderLook() -> SpeakReaderLookStore {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        return SpeakReaderLookStore(
            textSize: raisedReaderDock && isPad ? .extraLarge : .medium,
            theme: .sepia,
            font: .kanit,
            lineSpacing: raisedReaderDock ? .relaxed : .regular,
            dockVisibility: .init(isShown: true)
        )
    }
}
