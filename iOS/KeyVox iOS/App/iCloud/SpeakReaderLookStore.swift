import Combine
import Foundation

/// Owns the look the user chose for the full-screen Speak reader: its text size, theme, font,
/// line spacing, and whether its dock of playback controls shows. Each is saved as it changes and published, so an open reader follows a
/// change that arrives from another device. Only the containing app compiles this store.
@MainActor
final class SpeakReaderLookStore: ObservableObject {
    @Published var textSize: SpeakReaderTextSize {
        didSet {
            defaults?.set(textSize.rawValue, forKey: UserDefaultsKeys.App.speakReaderTextSize)
        }
    }

    @Published var theme: SpeakReaderTheme {
        didSet {
            defaults?.set(theme.rawValue, forKey: UserDefaultsKeys.App.speakReaderTheme)
        }
    }

    @Published var font: SpeakReaderFont {
        didSet {
            defaults?.set(font.rawValue, forKey: UserDefaultsKeys.App.speakReaderFont)
        }
    }

    @Published var lineSpacing: SpeakReaderLineSpacing {
        didSet {
            defaults?.set(lineSpacing.rawValue, forKey: UserDefaultsKeys.App.speakReaderLineSpacing)
        }
    }

    @Published var dockVisibility: SpeakReaderDockVisibility {
        didSet {
            defaults?.set(dockVisibility.rawValue, forKey: UserDefaultsKeys.App.speakReaderDockVisibility)
        }
    }

    private let defaults: UserDefaults?

    init(defaults: UserDefaults) {
        self.defaults = defaults

        textSize = defaults.string(forKey: UserDefaultsKeys.App.speakReaderTextSize)
            .flatMap(SpeakReaderTextSize.init(rawValue:)) ?? .default
        theme = defaults.string(forKey: UserDefaultsKeys.App.speakReaderTheme)
            .flatMap(SpeakReaderTheme.init(rawValue:)) ?? .default
        font = defaults.string(forKey: UserDefaultsKeys.App.speakReaderFont)
            .flatMap(SpeakReaderFont.init(rawValue:)) ?? .default
        lineSpacing = defaults.string(forKey: UserDefaultsKeys.App.speakReaderLineSpacing)
            .flatMap(SpeakReaderLineSpacing.init(rawValue:)) ?? .default
        dockVisibility = defaults.string(forKey: UserDefaultsKeys.App.speakReaderDockVisibility)
            .flatMap(SpeakReaderDockVisibility.init(rawValue:)) ?? .default
    }

    /// An in-memory look for the reader capture.
    init(
        textSize: SpeakReaderTextSize,
        theme: SpeakReaderTheme,
        font: SpeakReaderFont,
        lineSpacing: SpeakReaderLineSpacing,
        dockVisibility: SpeakReaderDockVisibility
    ) {
        defaults = nil
        self.textSize = textSize
        self.theme = theme
        self.font = font
        self.lineSpacing = lineSpacing
        self.dockVisibility = dockVisibility
    }

    func applyCloudTextSize(_ value: SpeakReaderTextSize) {
        guard textSize != value else { return }
        textSize = value
    }

    func applyCloudTheme(_ value: SpeakReaderTheme) {
        guard theme != value else { return }
        theme = value
    }

    func applyCloudFont(_ value: SpeakReaderFont) {
        guard font != value else { return }
        font = value
    }

    func applyCloudLineSpacing(_ value: SpeakReaderLineSpacing) {
        guard lineSpacing != value else { return }
        lineSpacing = value
    }

    func applyCloudDockVisibility(_ value: SpeakReaderDockVisibility) {
        guard dockVisibility != value else { return }
        dockVisibility = value
    }
}
