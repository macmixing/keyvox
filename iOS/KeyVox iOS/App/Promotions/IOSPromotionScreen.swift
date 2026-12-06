import Foundation

/// The screens a promotion's button can open in the iPhone app, by the names campaigns use.
enum IOSPromotionScreen: String, CaseIterable {
    case keyboardSettings = "keyboard-settings"
    /// Keyboard settings, scrolled to the Classic Theme setting.
    case keyboardTheme = "keyboard-theme"
    /// Keyboard settings, scrolled to the Compact Keys setting.
    case compactKeys = "keyboard-compact-keys"
    case keyboardLanguages = "keyboard-languages"
    case keyboardToolbar = "keyboard-toolbar"
    case systemSettings = "ios-settings"

    /// Every screen name, for the promotions audience.
    static var names: Set<String> {
        Set(allCases.map(\.rawValue))
    }
}
