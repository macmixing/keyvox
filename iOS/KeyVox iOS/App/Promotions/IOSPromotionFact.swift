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

    /// The facts that hold for these settings.
    @MainActor
    static func facts(from settingsStore: AppSettingsStore) -> Set<String> {
        Set(allCases.filter { $0.holds(in: settingsStore) }.map(\.rawValue))
    }

    /// Publishes the facts whenever a setting they depend on changes.
    @MainActor
    static func factsPublisher(from settingsStore: AppSettingsStore) -> AnyPublisher<Set<String>, Never> {
        settingsStore.objectWillChange
            .receive(on: DispatchQueue.main)
            .map { [weak settingsStore] _ in
                settingsStore.map { facts(from: $0) } ?? []
            }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

    @MainActor
    private func holds(in settingsStore: AppSettingsStore) -> Bool {
        switch self {
        case .keyboardHasOneTypingLanguage:
            return !settingsStore.keyboardTypingLanguageSelection.switchesLanguages
        case .keyboardUsesDefaultTheme:
            return settingsStore.keyboardTheme == .keyVox
        case .compactKeysOff:
            return !settingsStore.compactKeysEnabled
        }
    }
}
