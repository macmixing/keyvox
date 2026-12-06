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

    /// The capture-space playback card edge that puts the progress line just inside the card fade.
    @MainActor
    static var readerDockBottomY: CGFloat {
        UIDevice.current.userInterfaceIdiom == .pad ? 1836 : 2169
    }

    /// Pixel correction for centering the visible Kanit glyphs within the capture gap.
    @MainActor
    static var readerInkCenterAdjustment: CGFloat {
        UIDevice.current.userInterfaceIdiom == .pad ? -1.5 : -8.5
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
            lineSpacing: .regular,
            dockVisibility: .init(isShown: true)
        )
    }
}
