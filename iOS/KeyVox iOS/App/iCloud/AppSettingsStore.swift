import Combine
import CoreFoundation
import Foundation
import KeyVoxCore
import KeyVoxKeyboardThemes
import KeyVoxStyleRewrite

enum SessionDisableTiming: String, CaseIterable, Identifiable {
    case immediately
    case fiveMinutes
    case fifteenMinutes
    case thirtyMinutes
    case oneHour
    case never

    nonisolated static let `default`: SessionDisableTiming = .fifteenMinutes

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .immediately: return String(localized: "Immediately", comment: "Dictation settings picker for when the dictation session turns off after idle; timing option meaning right away.")
        case .fiveMinutes: return String(localized: "5 Minutes", comment: "Dictation settings picker for when the dictation session turns off after idle; timing option.")
        case .fifteenMinutes: return String(localized: "15 Minutes", comment: "Dictation settings picker for when the dictation session turns off after idle; timing option.")
        case .thirtyMinutes: return String(localized: "30 Minutes", comment: "Dictation settings picker for when the dictation session turns off after idle; timing option.")
        case .oneHour: return String(localized: "1 Hour", comment: "Dictation settings picker for when the dictation session turns off after idle; timing option.")
        case .never: return String(localized: "Never", comment: "Dictation settings picker for when the dictation session turns off after idle; timing option.")
        }
    }
    /// Returns the idle timeout before disabling, or `nil` if no timeout applies.
    /// When `nil`, check `keepsSessionActiveIndefinitely` to distinguish
    /// between immediate disable (`.immediately`) and never disable (`.never`)
    nonisolated var idleTimeout: TimeInterval? {
        switch self {
        case .immediately, .never: return nil
        case .fiveMinutes: return 300
        case .fifteenMinutes: return 900
        case .thirtyMinutes: return 1800
        case .oneHour: return 3600
        }
    }

    var keepsSessionActiveIndefinitely: Bool {
        self == .never
    }
}

enum SpeakTimeoutTiming: String, CaseIterable, Identifiable {
    case immediately
    case fiveMinutes
    case fifteenMinutes
    case thirtyMinutes
    case oneHour
    case never

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .immediately: return String(localized: "Immediately", comment: "KeyVox Speak settings picker for when the Speak engine unloads after idle; timing option meaning right away.")
        case .fiveMinutes: return String(localized: "5 Minutes", comment: "KeyVox Speak settings picker for when the Speak engine unloads after idle; timing option.")
        case .fifteenMinutes: return String(localized: "15 Minutes", comment: "KeyVox Speak settings picker for when the Speak engine unloads after idle; timing option.")
        case .thirtyMinutes: return String(localized: "30 Minutes", comment: "KeyVox Speak settings picker for when the Speak engine unloads after idle; timing option.")
        case .oneHour: return String(localized: "1 Hour", comment: "KeyVox Speak settings picker for when the Speak engine unloads after idle; timing option.")
        case .never: return String(localized: "Never", comment: "KeyVox Speak settings picker for when the Speak engine unloads after idle; timing option.")
        }
    }
    /// Returns the delay before unloading, or `nil` if no delay applies.
    /// When `nil`, check `keepsRuntimeWarmIndefinitely` to distinguish
    /// between immediate unload (`.immediately`) and never unload (`.never`)
    var unloadDelay: TimeInterval? {
        switch self {
        case .immediately, .never: return nil
        case .fiveMinutes: return 300
        case .fifteenMinutes: return 900
        case .thirtyMinutes: return 1800
        case .oneHour: return 3600
        }
    }

    /// Returns `true` when the runtime should remain warm without timeout.
    var keepsRuntimeWarmIndefinitely: Bool {
        self == .never
    }
}

@MainActor
final class AppSettingsStore: ObservableObject {
    private static let darwinNotificationCallback: CFNotificationCallback = { _, observer, name, _, _ in
        guard let observer,
              let notificationName = name?.rawValue as String? else {
            return
        }

        let store = Unmanaged<AppSettingsStore>.fromOpaque(observer).takeUnretainedValue()
        DispatchQueue.main.async {
            switch notificationName {
            case KeyVoxIPCBridge.Notification.vibeSelectionChanged:
                store.refreshSelectedVibeFromDefaults()
            case KeyVoxIPCBridge.Notification.listFormattingChanged:
                store.refreshListFormattingFromDefaults()
            case KeyVoxIPCBridge.Notification.autoParagraphsChanged:
                store.refreshAutoParagraphsFromDefaults()
            case KeyVoxIPCBridge.Notification.autoCapitalizationChanged:
                store.refreshAutoCapitalizationFromDefaults()
            case KeyVoxIPCBridge.Notification.autoCorrectionChanged:
                store.refreshAutoCorrectionFromDefaults()
            default:
                break
            }
        }
    }

    typealias TTSVoice = KeyVoxPlaybackVoice

    enum ActiveDictationProvider: String, CaseIterable, Identifiable {
        case whisper
        case parakeet

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .whisper:
                return "Whisper Base"
            case .parakeet:
                return "Parakeet v3"
            }
        }

        var modelID: DictationModelID {
            switch self {
            case .whisper:
                return .whisperBase
            case .parakeet:
                return .parakeetTdtV3
            }
        }

        var missingModelMessage: String {
            switch self {
            case .whisper:
                return String(localized: "Whisper model not found.", comment: "Dictation error message when the selected model is missing. Whisper is a brand name and stays in English.")
            case .parakeet:
                return String(localized: "Parakeet model not found.", comment: "Dictation error message when the selected model is missing. Parakeet is a brand name and stays in English.")
            }
        }

        var styleRewriteDictationModel: StyleRewriteDictationModel {
            switch self {
            case .whisper:
                return .whisper
            case .parakeet:
                return .parakeet
            }
        }
    }

    enum TriggerBinding: String, CaseIterable, Identifiable {
        case rightOption
        case leftOption
        case rightCommand
        case leftCommand
        case rightControl
        case leftControl
        case function

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .leftOption: return "Left Option (⌥)"
            case .rightOption: return "Right Option (⌥)"
            case .leftCommand: return "Left Command (⌘)"
            case .rightCommand: return "Right Command (⌘)"
            case .leftControl: return "Left Control (⌃)"
            case .rightControl: return "Right Control (⌃)"
            case .function: return "Fn (Function)"
            }
        }
    }

    @Published var triggerBinding: TriggerBinding {
        didSet {
            defaults.set(triggerBinding.rawValue, forKey: UserDefaultsKeys.triggerBinding)
        }
    }

    @Published var autoParagraphsEnabled: Bool {
        didSet {
            defaults.set(autoParagraphsEnabled, forKey: UserDefaultsKeys.autoParagraphsEnabled)
        }
    }

    @Published var listFormattingEnabled: Bool {
        didSet {
            defaults.set(listFormattingEnabled, forKey: UserDefaultsKeys.listFormattingEnabled)
        }
    }

    @Published var capsLockEnabled: Bool {
        didSet {
            defaults.set(capsLockEnabled, forKey: UserDefaultsKeys.capsLockEnabled)
        }
    }

    @Published var keyboardHapticsEnabled: Bool {
        didSet {
            defaults.set(keyboardHapticsEnabled, forKey: UserDefaultsKeys.keyboardHapticsEnabled)
        }
    }

    @Published var leftHandedKeyboardLayoutEnabled: Bool {
        didSet {
            defaults.set(leftHandedKeyboardLayoutEnabled, forKey: UserDefaultsKeys.leftHandedKeyboardLayoutEnabled)
        }
    }

    /// Which buttons the keyboard's toolbar shows and where. The keyboard reads the same saved
    /// layout, and iCloud syncs it across the user's devices. The starting layout is saved the first
    /// time the app runs, so the number pad's hand setting never moves the toolbar afterward.
    @Published var keyboardToolbarLayout: KeyboardToolbarLayout {
        didSet {
            defaults.set(
                KeyboardToolbarLayoutStorage.rawValue(for: keyboardToolbarLayout),
                forKey: UserDefaultsKeys.keyboardToolbarLayout
            )
        }
    }

    /// The languages the keyboard types in, by identifier, in space-bar order; empty until the user
    /// saves a choice (`KeyboardTypingLanguageSelection` resolves what the keyboard uses).
    @Published var keyboardTypingLanguages: [String] {
        didSet {
            defaults.set(keyboardTypingLanguages, forKey: UserDefaultsKeys.keyboardTypingLanguages)
        }
    }

    /// The letter layout the user chose for each typing language, by language identifier.
    @Published var keyboardLetterLayouts: [String: String] {
        didSet {
            defaults.set(keyboardLetterLayouts, forKey: UserDefaultsKeys.keyboardLetterLayouts)
        }
    }

    @Published var keyboardTheme: KeyboardThemeID {
        didSet {
            defaults.set(keyboardTheme.rawValue, forKey: UserDefaultsKeys.keyboardTheme)
        }
    }

    @Published var compactKeysEnabled: Bool {
        didSet {
            defaults.set(compactKeysEnabled, forKey: UserDefaultsKeys.compactKeysEnabled)
            if compactKeysEnabled == false {
                defaults.set(false, forKey: UserDefaultsKeys.compactKeysActive)
            }
        }
    }

    /// Whether the keyboard may split on an open foldable's inner display; turning it on shows the
    /// keyboard split again even if the user had pinched it together.
    @Published var splitKeyboardEnabled: Bool {
        didSet {
            defaults.set(splitKeyboardEnabled, forKey: UserDefaultsKeys.splitKeyboardEnabled)
            if splitKeyboardEnabled, oldValue == false {
                defaults.set(true, forKey: UserDefaultsKeys.splitKeyboardActive)
            }
        }
    }

    @Published var autoCapitalizationEnabled: Bool {
        didSet {
            defaults.set(autoCapitalizationEnabled, forKey: UserDefaultsKeys.autoCapitalizationEnabled)
        }
    }

    @Published var autoCorrectionEnabled: Bool {
        didSet {
            defaults.set(autoCorrectionEnabled, forKey: UserDefaultsKeys.autoCorrectionEnabled)
        }
    }

    @Published var shiftCapsLockEnabled: Bool {
        didSet {
            defaults.set(shiftCapsLockEnabled, forKey: UserDefaultsKeys.shiftCapsLockEnabled)
        }
    }

    @Published var predictiveTextEnabled: Bool {
        didSet {
            defaults.set(predictiveTextEnabled, forKey: UserDefaultsKeys.predictiveTextEnabled)
        }
    }

    @Published var swipeTypingEnabled: Bool {
        didSet {
            defaults.set(swipeTypingEnabled, forKey: UserDefaultsKeys.swipeTypingEnabled)
        }
    }

    @Published var emojiKeyboardEnabled: Bool {
        didSet {
            defaults.set(emojiKeyboardEnabled, forKey: UserDefaultsKeys.emojiKeyboardEnabled)
        }
    }

    @Published var periodShortcutEnabled: Bool {
        didSet {
            defaults.set(periodShortcutEnabled, forKey: UserDefaultsKeys.periodShortcutEnabled)
        }
    }

    @Published var opensOnNumberPage: Bool {
        didSet {
            defaults.set(opensOnNumberPage, forKey: UserDefaultsKeys.opensOnNumberPage)
        }
    }

    @Published var preferBuiltInMicrophone: Bool {
        didSet {
            defaults.set(preferBuiltInMicrophone, forKey: UserDefaultsKeys.preferBuiltInMicrophone)
        }
    }

    @Published var liveActivitiesEnabled: Bool {
        didSet {
            defaults.set(liveActivitiesEnabled, forKey: UserDefaultsKeys.liveActivitiesEnabled)
        }
    }

    @Published var sessionDisableTiming: SessionDisableTiming {
        didSet {
            defaults.set(sessionDisableTiming.rawValue, forKey: UserDefaultsKeys.sessionDisableTiming)
        }
    }

    @Published var speakTimeoutTiming: SpeakTimeoutTiming {
        didSet {
            defaults.set(speakTimeoutTiming.rawValue, forKey: UserDefaultsKeys.speakTimeoutTiming)
        }
    }

    @Published var ttsVoice: TTSVoice {
        didSet {
            defaults.set(ttsVoice.rawValue, forKey: UserDefaultsKeys.ttsVoice)
        }
    }

    @Published var activeDictationProvider: ActiveDictationProvider {
        didSet {
            defaults.set(activeDictationProvider.rawValue, forKey: UserDefaultsKeys.App.activeDictationProvider)
        }
    }

    @Published var whisperDictationLanguage: DictationLanguage {
        didSet {
            guard WhisperBaseLanguageCatalog.supports(whisperDictationLanguage) else {
                whisperDictationLanguage = .automatic
                return
            }
            defaults.set(
                whisperDictationLanguage.rawValue,
                forKey: UserDefaultsKeys.App.whisperDictationLanguage
            )
        }
    }

    @Published var selectedVibe: StyleRewriteStyle {
        didSet {
            defaults.set(selectedVibe.rawValue, forKey: UserDefaultsKeys.selectedVibe)
        }
    }

    private let defaults: UserDefaults
    private let canUseVibesProvider: () -> Bool
    private var observesKeyboardSettingChanges = false

    init(
        defaults: UserDefaults,
        canUseVibesProvider: @escaping () -> Bool = { true }
    ) {
        self.defaults = defaults
        self.canUseVibesProvider = canUseVibesProvider

        if let raw = defaults.string(forKey: UserDefaultsKeys.triggerBinding),
           let binding = TriggerBinding(rawValue: raw) {
            triggerBinding = binding
        } else {
            triggerBinding = .rightOption
        }

        autoParagraphsEnabled = Self.resolvedAutoParagraphsEnabled(from: defaults)
        listFormattingEnabled = Self.resolvedListFormattingEnabled(from: defaults)
        capsLockEnabled = defaults.object(forKey: UserDefaultsKeys.capsLockEnabled) as? Bool ?? false
        keyboardHapticsEnabled = defaults.object(forKey: UserDefaultsKeys.keyboardHapticsEnabled) as? Bool ?? true
        let isLeftHandedNumberPad = defaults.object(forKey: UserDefaultsKeys.leftHandedKeyboardLayoutEnabled) as? Bool ?? false
        leftHandedKeyboardLayoutEnabled = isLeftHandedNumberPad
        let toolbarLayout = KeyboardToolbarLayoutStorage.layout(in: defaults, isLeftHanded: isLeftHandedNumberPad)
        keyboardToolbarLayout = toolbarLayout
        if defaults.string(forKey: UserDefaultsKeys.keyboardToolbarLayout) == nil {
            defaults.set(KeyboardToolbarLayoutStorage.rawValue(for: toolbarLayout), forKey: UserDefaultsKeys.keyboardToolbarLayout)
        }
        keyboardTypingLanguages = defaults.stringArray(forKey: UserDefaultsKeys.keyboardTypingLanguages) ?? []
        keyboardLetterLayouts = defaults.dictionary(forKey: UserDefaultsKeys.keyboardLetterLayouts) as? [String: String] ?? [:]
        keyboardTheme = KeyboardThemeID.resolved(rawValue: defaults.string(forKey: UserDefaultsKeys.keyboardTheme))
        let restoredCompactKeysEnabled = defaults.object(forKey: UserDefaultsKeys.compactKeysEnabled) as? Bool ?? true
        compactKeysEnabled = restoredCompactKeysEnabled
        if restoredCompactKeysEnabled == false {
            defaults.set(false, forKey: UserDefaultsKeys.compactKeysActive)
        }
        splitKeyboardEnabled = defaults.object(forKey: UserDefaultsKeys.splitKeyboardEnabled) as? Bool ?? true
        autoCapitalizationEnabled = Self.resolvedAutoCapitalizationEnabled(from: defaults)
        autoCorrectionEnabled = Self.resolvedAutoCorrectionEnabled(from: defaults)
        shiftCapsLockEnabled = defaults.object(forKey: UserDefaultsKeys.shiftCapsLockEnabled) as? Bool ?? true
        predictiveTextEnabled = defaults.object(forKey: UserDefaultsKeys.predictiveTextEnabled) as? Bool ?? true
        swipeTypingEnabled = defaults.object(forKey: UserDefaultsKeys.swipeTypingEnabled) as? Bool ?? true
        emojiKeyboardEnabled = defaults.object(forKey: UserDefaultsKeys.emojiKeyboardEnabled) as? Bool ?? true
        periodShortcutEnabled = defaults.object(forKey: UserDefaultsKeys.periodShortcutEnabled) as? Bool ?? true
        opensOnNumberPage = defaults.object(forKey: UserDefaultsKeys.opensOnNumberPage) as? Bool ?? false
        preferBuiltInMicrophone = defaults.object(forKey: UserDefaultsKeys.preferBuiltInMicrophone) as? Bool ?? true
        liveActivitiesEnabled = defaults.object(forKey: UserDefaultsKeys.liveActivitiesEnabled) as? Bool ?? true
        if let raw = defaults.string(forKey: UserDefaultsKeys.sessionDisableTiming),
           let timing = SessionDisableTiming(rawValue: raw) {
            sessionDisableTiming = timing
        } else {
            sessionDisableTiming = .default
        }

        if let raw = defaults.string(forKey: UserDefaultsKeys.speakTimeoutTiming),
           let timing = SpeakTimeoutTiming(rawValue: raw) {
            speakTimeoutTiming = timing
        } else {
            speakTimeoutTiming = .fiveMinutes
        }

        if let raw = defaults.string(forKey: UserDefaultsKeys.ttsVoice),
           let voice = TTSVoice(rawValue: raw) {
            ttsVoice = voice
        } else {
            ttsVoice = .alba
        }

        activeDictationProvider = Self.resolvedActiveDictationProvider(from: defaults)
        whisperDictationLanguage = Self.resolvedWhisperDictationLanguage(from: defaults)

        selectedVibe = Self.resolvedSelectedVibe(
            from: defaults,
            canUseVibes: canUseVibesProvider()
        )
        if defaults.string(forKey: UserDefaultsKeys.selectedVibe) != selectedVibe.rawValue {
            defaults.set(selectedVibe.rawValue, forKey: UserDefaultsKeys.selectedVibe)
        }
        registerKeyboardSettingObservers()
    }

    deinit {
        guard observesKeyboardSettingChanges else { return }
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterRemoveEveryObserver(center, Unmanaged.passUnretained(self).toOpaque())
    }

    nonisolated static func resolvedSelectedVibe(
        from defaults: UserDefaults,
        canUseVibes: Bool
    ) -> StyleRewriteStyle {
        guard canUseVibes else {
            return .none
        }

        if let raw = defaults.string(forKey: UserDefaultsKeys.selectedVibe),
           let style = StyleRewriteStyle(rawValue: raw) {
            return style
        }

        return .none
    }

    nonisolated static func resolvedActiveDictationProvider(from defaults: UserDefaults) -> ActiveDictationProvider {
        if let raw = defaults.string(forKey: UserDefaultsKeys.App.activeDictationProvider),
           let provider = ActiveDictationProvider(rawValue: raw) {
            return provider
        }

        return .whisper
    }

    nonisolated static func resolvedWhisperDictationLanguage(from defaults: UserDefaults) -> DictationLanguage {
        let persistedLanguage = defaults
            .string(forKey: UserDefaultsKeys.App.whisperDictationLanguage)
            .map { DictationLanguage(rawValue: $0) }
        if let persistedLanguage,
           WhisperBaseLanguageCatalog.supports(persistedLanguage) {
            return persistedLanguage
        }

        return .automatic
    }

    nonisolated static func resolvedAutoParagraphsEnabled(from defaults: UserDefaults) -> Bool {
        defaults.object(forKey: UserDefaultsKeys.autoParagraphsEnabled) as? Bool ?? true
    }

    nonisolated static func resolvedListFormattingEnabled(from defaults: UserDefaults) -> Bool {
        defaults.object(forKey: UserDefaultsKeys.listFormattingEnabled) as? Bool ?? true
    }

    nonisolated static func resolvedAutoCapitalizationEnabled(from defaults: UserDefaults) -> Bool {
        defaults.object(forKey: UserDefaultsKeys.autoCapitalizationEnabled) as? Bool ?? true
    }

    nonisolated static func resolvedAutoCorrectionEnabled(from defaults: UserDefaults) -> Bool {
        defaults.object(forKey: UserDefaultsKeys.autoCorrectionEnabled) as? Bool ?? true
    }

    func refreshSelectedVibeFromDefaults() {
        let style = Self.resolvedSelectedVibe(
            from: defaults,
            canUseVibes: canUseVibesProvider()
        )
        guard selectedVibe != style else { return }
        selectedVibe = style
    }

    func refreshListFormattingFromDefaults() {
        let isEnabled = Self.resolvedListFormattingEnabled(from: defaults)
        guard listFormattingEnabled != isEnabled else { return }
        listFormattingEnabled = isEnabled
    }

    func refreshAutoParagraphsFromDefaults() {
        let isEnabled = Self.resolvedAutoParagraphsEnabled(from: defaults)
        guard autoParagraphsEnabled != isEnabled else { return }
        autoParagraphsEnabled = isEnabled
    }

    func refreshAutoCapitalizationFromDefaults() {
        let isEnabled = Self.resolvedAutoCapitalizationEnabled(from: defaults)
        guard autoCapitalizationEnabled != isEnabled else { return }
        autoCapitalizationEnabled = isEnabled
    }

    func refreshAutoCorrectionFromDefaults() {
        let isEnabled = Self.resolvedAutoCorrectionEnabled(from: defaults)
        guard autoCorrectionEnabled != isEnabled else { return }
        autoCorrectionEnabled = isEnabled
    }

    private func registerKeyboardSettingObservers() {
        guard observesKeyboardSettingChanges == false else { return }
        observesKeyboardSettingChanges = true

        let center = CFNotificationCenterGetDarwinNotifyCenter()
        [
            KeyVoxIPCBridge.Notification.vibeSelectionChanged,
            KeyVoxIPCBridge.Notification.listFormattingChanged,
            KeyVoxIPCBridge.Notification.autoParagraphsChanged,
            KeyVoxIPCBridge.Notification.autoCapitalizationChanged,
            KeyVoxIPCBridge.Notification.autoCorrectionChanged,
        ].forEach { notificationName in
            CFNotificationCenterAddObserver(
                center,
                Unmanaged.passUnretained(self).toOpaque(),
                Self.darwinNotificationCallback,
                notificationName as CFString,
                nil,
                .deliverImmediately
            )
        }
    }

    func applyCloudTriggerBinding(_ value: TriggerBinding) {
        guard triggerBinding != value else { return }
        triggerBinding = value
    }

    func applyCloudAutoParagraphsEnabled(_ value: Bool) {
        guard autoParagraphsEnabled != value else { return }
        autoParagraphsEnabled = value
    }

    func applyCloudListFormattingEnabled(_ value: Bool) {
        guard listFormattingEnabled != value else { return }
        listFormattingEnabled = value
    }

    func applyCloudKeyboardToolbarLayout(_ value: KeyboardToolbarLayout) {
        guard keyboardToolbarLayout != value else { return }
        keyboardToolbarLayout = value
    }
}
