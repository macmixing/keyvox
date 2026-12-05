import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct AppSettingsStoreKeyboardToolbarTests {
    private func makeDefaults() throws -> (defaults: UserDefaults, suiteName: String) {
        let suiteName = "AppSettingsStoreKeyboardToolbarTests.\(UUID().uuidString)"
        return (try #require(UserDefaults(suiteName: suiteName)), suiteName)
    }

    @Test func aNewInstallStartsWithTheDefaultLayout() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(AppSettingsStore(defaults: defaults).keyboardToolbarLayout == .default)
    }

    @Test func aLeftHandedNumberPadStartsWithTheMirroredLayoutAndKeepsIt() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(true, forKey: UserDefaultsKeys.leftHandedKeyboardLayoutEnabled)

        #expect(AppSettingsStore(defaults: defaults).keyboardToolbarLayout == .starting(isLeftHanded: true))

        AppSettingsStore(defaults: defaults).leftHandedKeyboardLayoutEnabled = false

        #expect(AppSettingsStore(defaults: defaults).keyboardToolbarLayout == .starting(isLeftHanded: true))
        #expect(KeyboardAppSettingsStore(defaults: defaults).toolbarLayout.startSpaces.mapKeys(\.rawValue)
            == AppToolbarLayout.starting(isLeftHanded: true).startSpaces.mapKeys(\.rawValue))
    }

    @Test func everyChangeIsSavedAndRestored() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = AppSettingsStore(defaults: defaults)
        let layout = try #require(AppToolbarLayout(startSpaces: [.settings: 5, .vibes: 0, .lists: 7, .microphone: 2]))

        store.keyboardToolbarLayout = layout

        #expect(AppSettingsStore(defaults: defaults).keyboardToolbarLayout == layout)
    }

    @Test func theKeyboardReadsTheLayoutTheAppSaves() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let layout = try #require(AppToolbarLayout.default.removing(.dictionary))

        AppSettingsStore(defaults: defaults).keyboardToolbarLayout = layout

        #expect(KeyboardAppSettingsStore(defaults: defaults).toolbarLayout.startSpaces.mapKeys(\.rawValue)
            == layout.startSpaces.mapKeys(\.rawValue))
    }

    @Test func aSavedLayoutThatBreaksTheRulesStartsFromTheDefault() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set("not a layout", forKey: UserDefaultsKeys.keyboardToolbarLayout)

        #expect(AppSettingsStore(defaults: defaults).keyboardToolbarLayout == .default)
    }
}

private extension Dictionary {
    /// The same values under keys of another type, to compare the app's and the keyboard's copies
    /// of a shared type.
    func mapKeys<NewKey: Hashable>(_ transform: (Key) -> NewKey) -> [NewKey: Value] {
        Dictionary<NewKey, Value>(uniqueKeysWithValues: map { (transform($0.key), $0.value) })
    }
}

/// The containing app's toolbar types; the test target compiles its own copies for the keyboard.
private typealias AppToolbarLayout = KeyVox_iOS.KeyboardToolbarLayout
private typealias AppToolbarLayoutStorage = KeyVox_iOS.KeyboardToolbarLayoutStorage
private typealias AppToolbarButton = KeyVox_iOS.KeyboardToolbarButton
