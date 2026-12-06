import Foundation
import UIKit

/// Launch-only fixtures for the App Store captures on the screenshot branch.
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

    private static let sampleLanguage = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en").language

    static let weeklyWords = 60_876
    static var latestTranscription: String {
        switch sampleLanguage.languageCode?.identifier {
        case "de":
            return """
            Sag John, er soll auf dem Heimweg ein paar Sachen mitbringen:

            1. Pasta
            2. Tomatensoße
            """
        case "es":
            return """
            Dile a John que compre un par de cosas de camino a casa:

            1. Pasta
            2. Salsa de tomate
            """
        case "fr":
            return """
            Dis à John de prendre deux ou trois choses en rentrant :

            1. Des pâtes
            2. De la sauce tomate
            """
        default:
            return """
            Tell John to pick up a couple of things on the way home:

            1. Pasta
            2. Red gravy
            """
        }
    }

    static var speakTranscript: String {
        switch sampleLanguage.languageCode?.identifier {
        case "de":
            return "KeyVox Speak verwandelt kopierten Text in natürlich klingende Sprache, komplett auf dem Gerät, ohne Accounts oder Abos. Probier es noch heute aus!"
        case "es":
            return "KeyVox Speak convierte el texto copiado en audio con voz natural, todo en el dispositivo, sin cuentas ni suscripciones. ¡Pruébalo hoy!"
        case "fr":
            let exclamation = sampleLanguage.region == .canada ? "!" : " !"
            return "KeyVox Speak transforme le texte copié en audio parlé naturel, entièrement sur l’appareil, sans compte ni abonnement. Essayez-le dès aujourd’hui\(exclamation)"
        default:
            return "KeyVox Speak lets you turn copied text into natural spoken audio, fully on-device, with no accounts, or subscriptions. Try it today!"
        }
    }

    static var readerTranscript: String {
        switch sampleLanguage.languageCode?.identifier {
        case "de":
            return """
            Großartige Worte verdienen es, auf deine Weise erlebt zu werden.

            KeyVox erweckt sie zum Leben – mit Stimmen, die natürlich klingen, und einem Leseerlebnis, das sich ganz nach dir anfühlt. Wähle deine Lieblingsschrift, passe den Abstand an und finde den perfekten Look für jeden Moment.
            """
        case "es":
            return """
            Las palabras que importan merecen disfrutarse a tu manera.

            KeyVox les da vida con voces que suenan naturales. Disfruta de una experiencia de lectura a tu medida. Selecciona tu tipo de letra favorito, ajusta el espaciado y encuentra el aspecto perfecto para cada momento.
            """
        case "fr":
            return """
            Les beaux mots méritent d’être savourés à votre façon.

            KeyVox leur donne vie, avec des voix au son naturel et une expérience de lecture entièrement à votre image. Choisissez votre police préférée, ajustez l’espacement et trouvez l’apparence parfaite pour chaque moment.
            """
        default:
            return """
            Great words deserve to be experienced your way.

            Read along as KeyVox brings them to life, with voices that sound natural and a reading experience that feels entirely your own. Choose your favorite font, adjust the spacing, and find the perfect look for every moment.
            """
        }
    }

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
