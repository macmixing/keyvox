import Combine
import Foundation

/// Owns the shared page look the user chose (text size, theme, font, and line spacing) along with
/// whether the Speak reader's dock of playback controls shows. Each is saved as it changes and
/// published, so an open page follows a change that arrives from another device. Only the
/// containing app compiles this store.
@MainActor
final class PageLookStore: ObservableObject {
    @Published var textSize: PageTextSize {
        didSet {
            defaults.set(textSize.rawValue, forKey: UserDefaultsKeys.App.speakReaderTextSize)
        }
    }

    @Published var theme: PageTheme {
        didSet {
            defaults.set(theme.rawValue, forKey: UserDefaultsKeys.App.speakReaderTheme)
        }
    }

    @Published var font: PageFont {
        didSet {
            defaults.set(font.rawValue, forKey: UserDefaultsKeys.App.speakReaderFont)
        }
    }

    @Published var lineSpacing: PageLineSpacing {
        didSet {
            defaults.set(lineSpacing.rawValue, forKey: UserDefaultsKeys.App.speakReaderLineSpacing)
        }
    }

    @Published var dockVisibility: SpeakReaderDockVisibility {
        didSet {
            defaults.set(dockVisibility.rawValue, forKey: UserDefaultsKeys.App.speakReaderDockVisibility)
        }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults

        textSize = defaults.string(forKey: UserDefaultsKeys.App.speakReaderTextSize)
            .flatMap(PageTextSize.init(rawValue:)) ?? .default
        theme = defaults.string(forKey: UserDefaultsKeys.App.speakReaderTheme)
            .flatMap(PageTheme.init(rawValue:)) ?? .default
        font = defaults.string(forKey: UserDefaultsKeys.App.speakReaderFont)
            .flatMap(PageFont.init(rawValue:)) ?? .default
        lineSpacing = defaults.string(forKey: UserDefaultsKeys.App.speakReaderLineSpacing)
            .flatMap(PageLineSpacing.init(rawValue:)) ?? .default
        dockVisibility = defaults.string(forKey: UserDefaultsKeys.App.speakReaderDockVisibility)
            .flatMap(SpeakReaderDockVisibility.init(rawValue:)) ?? .default
    }

    func applyCloudTextSize(_ value: PageTextSize) {
        guard textSize != value else { return }
        textSize = value
    }

    func applyCloudTheme(_ value: PageTheme) {
        guard theme != value else { return }
        theme = value
    }

    func applyCloudFont(_ value: PageFont) {
        guard font != value else { return }
        font = value
    }

    func applyCloudLineSpacing(_ value: PageLineSpacing) {
        guard lineSpacing != value else { return }
        lineSpacing = value
    }

    func applyCloudDockVisibility(_ value: SpeakReaderDockVisibility) {
        guard dockVisibility != value else { return }
        dockVisibility = value
    }
}
