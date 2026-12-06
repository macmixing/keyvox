import Foundation

/// Opens the screen a promotion's button names.
@MainActor
enum IOSPromotionScreenOpener {
    static func open(_ screen: IOSPromotionScreen, appTabRouter: AppTabRouter) {
        switch screen {
        case .keyboardSettings:
            appTabRouter.openSettings(path: [.keyboard])
        case .keyboardTheme:
            appTabRouter.openSettings(path: [.keyboardSection(.classicTheme)])
        case .compactKeys:
            appTabRouter.openSettings(path: [.keyboardSection(.compactKeys)])
        case .keyboardLanguages:
            appTabRouter.openSettings(path: [.keyboard, .keyboardLanguages])
        case .keyboardToolbar:
            appTabRouter.openSettings(path: [.keyboard, .keyboardToolbar])
        case .systemSettings:
            Task {
                _ = await DictationShortcutSettingsOpener.open()
            }
        }
    }
}
