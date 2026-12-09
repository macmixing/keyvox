import Foundation
import KeyVoxKeyboardThemes
import KeyVoxStyleRewrite
import KeyVoxTypingLanguageCatalog

final class KeyboardAppSettingsStore {
    private enum EnvironmentKeys {
        static let bypassVibesTrial = "KEYVOX_BYPASS_VIBES_TRIAL"
    }

    private let defaults: UserDefaults?
    private let isVibesAIInstalledProvider: () -> Bool

    init(
        defaults: UserDefaults? = UserDefaults(suiteName: KeyVoxIPCBridge.appGroupID),
        isVibesAIInstalledProvider: @escaping () -> Bool = {
            KeyboardModelAvailability.isVibesAIInstalled()
        }
    ) {
        self.defaults = defaults
        self.isVibesAIInstalledProvider = isVibesAIInstalledProvider
    }

    var hasCompletedOnboarding: Bool {
        defaults?.bool(forKey: UserDefaultsKeys.App.hasCompletedOnboarding) == true
    }

    var selectedVibeTitle: String {
        selectedVibe.displayName
    }

    var selectedVibeStyle: StyleRewriteStyle {
        selectedVibe
    }

    var isVibesAvailable: Bool {
        true
    }

    var isVibesAIInstalled: Bool {
        isVibesAIInstalledProvider()
    }

    var canUseVibes: Bool {
        guard isVibesAvailable else { return false }
        if isVibesTrialBypassedForCurrentBuild {
            return true
        }

        if defaults?.bool(forKey: UserDefaultsKeys.App.isVibesUnlocked) == true {
            return true
        }

        guard let trialStartedAt = defaults?.object(forKey: UserDefaultsKeys.App.vibesTrialStartedAt) as? Date else {
            return false
        }

        return Date().timeIntervalSince(trialStartedAt) < effectiveVibesTrialDuration
    }

    private var effectiveVibesTrialDuration: TimeInterval {
        #if DEBUG
        let storedDebugDuration = defaults?.double(forKey: UserDefaultsKeys.App.debugVibesTrialDuration) ?? 0
        if storedDebugDuration > 0 {
            return storedDebugDuration
        }
        #endif

        return KeyVoxVibesTrialPolicy.duration
    }

    private var isVibesTrialBypassedForCurrentBuild: Bool {
        #if DEBUG
        let value = ProcessInfo.processInfo.environment[EnvironmentKeys.bypassVibesTrial]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return value == "1" || value == "true" || value == "yes"
        #else
        return false
        #endif
    }

    var selectedVibe: StyleRewriteStyle {
        guard canUseVibes, isVibesAIInstalled else {
            return .none
        }

        guard let rawValue = defaults?.string(forKey: UserDefaultsKeys.selectedVibe),
              let style = StyleRewriteStyle(rawValue: rawValue) else {
            return .none
        }

        return style.resolvedForModelAvailability(isVibesAvailable)
    }

    func normalizeSelectedVibeIfNeeded() {
        guard let rawValue = defaults?.string(forKey: UserDefaultsKeys.selectedVibe),
              let style = StyleRewriteStyle(rawValue: rawValue) else {
            return
        }

        let resolvedStyle = canUseVibes && isVibesAIInstalled ? style : .none
        guard resolvedStyle != style else { return }
        defaults?.set(resolvedStyle.rawValue, forKey: UserDefaultsKeys.selectedVibe)
        KeyVoxIPCBridge.publishVibeSelectionChanged()
    }

    @discardableResult
    func advanceSelectedVibe() -> String {
        guard canUseVibes, isVibesAIInstalled else {
            defaults?.set(StyleRewriteStyle.none.rawValue, forKey: UserDefaultsKeys.selectedVibe)
            KeyVoxIPCBridge.publishVibeSelectionChanged()
            return StyleRewriteStyle.none.displayName
        }

        let styles = StyleRewriteStyle.allCases
        guard styles.isEmpty == false else { return selectedVibe.displayName }
        let currentStyle = selectedVibe
        let currentIndex = styles.firstIndex(of: currentStyle) ?? 0
        let nextIndex = (currentIndex + 1) % styles.count
        let nextStyle = styles[nextIndex]
        defaults?.set(nextStyle.rawValue, forKey: UserDefaultsKeys.selectedVibe)
        KeyVoxIPCBridge.publishVibeSelectionChanged()
        return nextStyle.displayName
    }

    var isListFormattingEnabled: Bool {
        defaults?.object(forKey: UserDefaultsKeys.listFormattingEnabled) as? Bool ?? true
    }

    var isAutoParagraphsEnabled: Bool {
        defaults?.object(forKey: UserDefaultsKeys.autoParagraphsEnabled) as? Bool ?? true
    }

    var isLeftHandedKeyboardLayoutEnabled: Bool {
        defaults?.object(forKey: UserDefaultsKeys.leftHandedKeyboardLayoutEnabled) as? Bool ?? false
    }

    /// Which buttons the user's toolbar shows and where, as saved in the KeyVox app.
    var toolbarLayout: KeyboardToolbarLayout {
        KeyboardToolbarLayoutStorage.layout(in: defaults, isLeftHanded: isLeftHandedKeyboardLayoutEnabled)
    }

    /// The typeface the user chose for their pages in the KeyVox app, which the Clips drawer
    /// shows their words in.
    var pageFont: PageFont {
        defaults?.string(forKey: UserDefaultsKeys.App.speakReaderFont).flatMap(PageFont.init(rawValue:)) ?? .default
    }

    var keyboardTheme: KeyboardThemeID {
        KeyboardThemeID.resolved(rawValue: defaults?.string(forKey: UserDefaultsKeys.keyboardTheme))
    }

    var isCompactKeysEnabled: Bool {
        defaults?.object(forKey: UserDefaultsKeys.compactKeysEnabled) as? Bool ?? true
    }

    var isCompactKeysActive: Bool {
        defaults?.object(forKey: UserDefaultsKeys.compactKeysActive) as? Bool ?? false
    }

    func setCompactKeysActive(_ active: Bool) {
        defaults?.set(active, forKey: UserDefaultsKeys.compactKeysActive)
    }

    var isSplitKeyboardEnabled: Bool {
        defaults?.object(forKey: UserDefaultsKeys.splitKeyboardEnabled) as? Bool ?? true
    }

    /// Whether the keyboard is split where it may split; split until the user pinches it together.
    var isSplitKeyboardActive: Bool {
        defaults?.object(forKey: UserDefaultsKeys.splitKeyboardActive) as? Bool ?? true
    }

    func setSplitKeyboardActive(_ active: Bool) {
        defaults?.set(active, forKey: UserDefaultsKeys.splitKeyboardActive)
    }

    var isAutoCapitalizationEnabled: Bool {
        defaults?.object(forKey: UserDefaultsKeys.autoCapitalizationEnabled) as? Bool ?? true
    }

    var isAutoCorrectionEnabled: Bool {
        defaults?.object(forKey: UserDefaultsKeys.autoCorrectionEnabled) as? Bool ?? true
    }

    var isShiftCapsLockEnabled: Bool {
        defaults?.object(forKey: UserDefaultsKeys.shiftCapsLockEnabled) as? Bool ?? true
    }

    var isPredictiveTextEnabled: Bool {
        defaults?.object(forKey: UserDefaultsKeys.predictiveTextEnabled) as? Bool ?? true
    }

    var isSwipeTypingEnabled: Bool {
        defaults?.object(forKey: UserDefaultsKeys.swipeTypingEnabled) as? Bool ?? true
    }

    var isEmojiKeyboardEnabled: Bool {
        defaults?.object(forKey: UserDefaultsKeys.emojiKeyboardEnabled) as? Bool ?? true
    }

    var isPeriodShortcutEnabled: Bool {
        defaults?.object(forKey: UserDefaultsKeys.periodShortcutEnabled) as? Bool ?? true
    }

    var prefersBuiltInMicrophone: Bool {
        defaults?.object(forKey: UserDefaultsKeys.preferBuiltInMicrophone) as? Bool ?? true
    }

    /// The typing languages the user saved in the KeyVox app, kept to those in `catalog`, with the
    /// layout chosen for each.
    func typingLanguageSelection(catalog: TypingLanguageCatalog) -> KeyboardTypingLanguageSelection {
        KeyboardTypingLanguageSelection(
            savedLanguages: defaults?.stringArray(forKey: UserDefaultsKeys.keyboardTypingLanguages) ?? [],
            savedLetterLayouts: defaults?.dictionary(forKey: UserDefaultsKeys.keyboardLetterLayouts) as? [String: String] ?? [:],
            catalog: catalog,
            fallbackLanguage: KeyboardTypingLanguageSelection.systemFallbackLanguage
        )
    }

    /// The typing language the keyboard last typed in.
    var lastTypingLanguage: String? {
        get { defaults?.string(forKey: UserDefaultsKeys.keyboardActiveTypingLanguage) }
        set { defaults?.set(newValue, forKey: UserDefaultsKeys.keyboardActiveTypingLanguage) }
    }

    var opensOnNumberPage: Bool {
        defaults?.object(forKey: UserDefaultsKeys.opensOnNumberPage) as? Bool ?? false
    }

    @discardableResult
    func toggleListFormatting() -> Bool {
        let updatedValue = !isListFormattingEnabled
        defaults?.set(updatedValue, forKey: UserDefaultsKeys.listFormattingEnabled)
        KeyVoxIPCBridge.publishListFormattingChanged()
        return updatedValue
    }

    @discardableResult
    func toggleAutoParagraphs() -> Bool {
        let updatedValue = !isAutoParagraphsEnabled
        defaults?.set(updatedValue, forKey: UserDefaultsKeys.autoParagraphsEnabled)
        KeyVoxIPCBridge.publishAutoParagraphsChanged()
        return updatedValue
    }

    @discardableResult
    func toggleAutoCapitalization() -> Bool {
        let updatedValue = !isAutoCapitalizationEnabled
        defaults?.set(updatedValue, forKey: UserDefaultsKeys.autoCapitalizationEnabled)
        KeyVoxIPCBridge.publishAutoCapitalizationChanged()
        return updatedValue
    }

    @discardableResult
    func toggleAutoCorrection() -> Bool {
        let updatedValue = !isAutoCorrectionEnabled
        defaults?.set(updatedValue, forKey: UserDefaultsKeys.autoCorrectionEnabled)
        KeyVoxIPCBridge.publishAutoCorrectionChanged()
        return updatedValue
    }
}
