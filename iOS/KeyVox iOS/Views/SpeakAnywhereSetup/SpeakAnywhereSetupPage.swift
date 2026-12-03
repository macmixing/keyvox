import Foundation

/// The Speak Anywhere shortcut steps, in the dictation shortcut guide's order. The Speak sheets
/// and the Speak settings cover show the same pages.
enum SpeakAnywhereSetupPage: Int, CaseIterable, Hashable {
    case shortcutIntro = 1
    case addShortcut
    case actionButtonIntro
    case actionButtonSettings
    case actionButtonShortcutOption
    case actionButtonShortcutSelection
    case tryIt

    /// The pages shown on this device.
    static var available: [Self] {
        pages(isPad: AppDevice.isPad)
    }

    /// iPad has no Action Button, so it skips those pages and its steps end once the shortcut
    /// is added.
    static func pages(isPad: Bool) -> [Self] {
        isPad ? allCases.filter { $0.isActionButtonPage == false } : allCases
    }

    /// Whether this page teaches, or needs, the Action Button.
    var isActionButtonPage: Bool {
        switch self {
        case .shortcutIntro, .addShortcut:
            false
        case .actionButtonIntro, .actionButtonSettings, .actionButtonShortcutOption,
             .actionButtonShortcutSelection, .tryIt:
            true
        }
    }

    /// The sentence drawn into the page's video, which is also its VoiceOver label and its
    /// translated caption. The intro page's video has no words, and the try-it page has no video.
    var videoAccessibilityLabel: String? {
        switch self {
        case .shortcutIntro:
            nil
        case .addShortcut:
            String(localized: "Tap the button below to add the KeyVox shortcut.", comment: "VoiceOver label for the Speak Anywhere shortcut setup video on the Add Shortcut page. KeyVox is a brand name and stays in English.")
        case .actionButtonIntro:
            String(localized: "Speak with the Action Button.", comment: "VoiceOver label and caption for the Speak Anywhere shortcut setup video introducing the Action Button, which starts KeyVox Speak reading copied text aloud. Use Apple's official name for the Action Button in this language.")
        case .actionButtonSettings:
            String(localized: "Open iPhone Settings and tap “Action Button.”", comment: "VoiceOver label for the Speak Anywhere shortcut setup video showing the Action Button page in Settings. Use Apple's official names for Settings and Action Button in this language.")
        case .actionButtonShortcutOption:
            String(localized: "Swipe through the options and find “Shortcut,” then tap “Choose a Shortcut…”", comment: "VoiceOver label for the Speak Anywhere shortcut setup video showing the Action Button options. Use Apple's official names for the Shortcut option and the Choose a Shortcut… button in this language.")
        case .actionButtonShortcutSelection:
            String(localized: "Tap “Speak Anywhere.”", comment: "VoiceOver label and caption for the Speak Anywhere shortcut setup video showing the shortcut list. “Speak Anywhere” is the name of the bundled KeyVox shortcut and stays in English.")
        case .tryIt:
            nil
        }
    }

    /// The page's video, with the real pixel size of its file. The intro, Settings and Shortcut
    /// option videos are the dictation shortcut guide's own files.
    var videoAsset: DictationShortcutSetupVideoAsset? {
        switch self {
        case .shortcutIntro:
            DictationShortcutSetupPage.shortcutIntro.videoAsset
        case .addShortcut:
            DictationShortcutSetupVideoAsset(
                name: "SpeakAnywhereAddShortcutPage",
                pixelWidth: 1170,
                pixelHeight: 2100
            )
        case .actionButtonIntro:
            DictationShortcutSetupVideoAsset(
                name: "SpeakAnywhereActionButtonIntro",
                pixelWidth: 2150,
                pixelHeight: 2450,
                viewportPixelWidth: 1170
            )
        case .actionButtonSettings:
            DictationShortcutSetupPage.actionButtonSettings.videoAsset
        case .actionButtonShortcutOption:
            DictationShortcutSetupPage.actionButtonShortcutOption.videoAsset
        case .actionButtonShortcutSelection:
            DictationShortcutSetupVideoAsset(
                name: "SpeakAnywhereActionButtonShortcutSelection",
                pixelWidth: 1170,
                pixelHeight: 2450
            )
        case .tryIt:
            nil
        }
    }
}
