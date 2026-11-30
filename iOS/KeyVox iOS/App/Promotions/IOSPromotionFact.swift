import Combine
import Foundation
import KeyVoxKeyboardThemes

/// Facts about the user that campaigns can show while, by the names campaigns use.
enum IOSPromotionFact: String, CaseIterable {
    /// The keyboard types in only one language.
    case keyboardHasOneTypingLanguage = "keyboard-one-typing-language"
    /// The keyboard uses its default theme.
    case keyboardUsesDefaultTheme = "keyboard-default-theme"
    /// Compact Keys is turned off; it is on by default.
    case compactKeysOff = "compact-keys-off"
    /// The device has a hinge.
    case deviceHasHinge = "device-has-hinge"

    /// The facts that hold for these settings and this device.
    @MainActor
    static func facts(from settingsStore: AppSettingsStore, hingePresence: AppHingePresence) -> Set<String> {
        Set(allCases.filter { $0.holds(in: settingsStore, hingePresence: hingePresence) }.map(\.rawValue))
    }

    /// Publishes the facts whenever a setting or device state they depend on changes.
    @MainActor
    static func factsPublisher(
        from settingsStore: AppSettingsStore,
        hingePresence: AppHingePresence
    ) -> AnyPublisher<Set<String>, Never> {
        settingsStore.objectWillChange
            .merge(with: hingePresence.objectWillChange)
            .receive(on: DispatchQueue.main)
            .map { [weak settingsStore, weak hingePresence] _ in
                guard let settingsStore, let hingePresence else { return [] }
                return facts(from: settingsStore, hingePresence: hingePresence)
            }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

    @MainActor
    private func holds(in settingsStore: AppSettingsStore, hingePresence: AppHingePresence) -> Bool {
        switch self {
        case .keyboardHasOneTypingLanguage:
            return !settingsStore.keyboardTypingLanguageSelection.switchesLanguages
        case .keyboardUsesDefaultTheme:
            return settingsStore.keyboardTheme == .keyVox
        case .compactKeysOff:
            return !settingsStore.compactKeysEnabled
        case .deviceHasHinge:
            return hingePresence.hasHinge
        }
    }
}
