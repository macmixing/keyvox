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

    @Test func aDropWinsOverARemoteLayoutThatArrivedDuringTheDrag() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = AppSettingsStore(defaults: defaults)
        let editor = KeyboardToolbarEditor(
            settingsStore: store,
            defaults: defaults,
            haptics: NoOpHaptics(),
            motion: { KeyboardToolbarMotion(reduceMotion: true) }
        )
        let remote = try #require(AppToolbarLayout.default.removing(.speak))
        let dropped = try #require(AppToolbarLayout.default.removing(.lists))

        editor.beginDrag()
        store.applyCloudKeyboardToolbarLayout(remote)
        editor.dragMoved(.lists, to: .belowTray)
        editor.endDrag(.lists, at: .belowTray)

        #expect(editor.layout == dropped)
        #expect(store.keyboardToolbarLayout == dropped)

        // A later UI-only change must not overwrite the saved drop.
        editor.tapBackground()
        #expect(editor.layout == dropped)
        #expect(store.keyboardToolbarLayout == dropped)
    }

    @Test func aRemoteLayoutThatArrivedDuringACancelledDragAppliesWhenItEnds() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = AppSettingsStore(defaults: defaults)
        let editor = KeyboardToolbarEditor(
            settingsStore: store,
            defaults: defaults,
            haptics: NoOpHaptics(),
            motion: { KeyboardToolbarMotion(reduceMotion: true) }
        )
        let remote = try #require(AppToolbarLayout.default.removing(.speak))

        editor.beginDrag()
        store.applyCloudKeyboardToolbarLayout(remote)
        editor.dragMoved(.settings, to: .belowTray)
        editor.endDrag(.settings, at: .belowTray)

        #expect(editor.layout == remote)
        #expect(store.keyboardToolbarLayout == remote)
    }

    @Test func keyboardTypingTogglesPersistLocallyAndRefreshAppSettingsStore() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let appStore = AppSettingsStore(defaults: defaults)
        let keyboardStore = KeyboardAppSettingsStore(defaults: defaults)

        #expect(appStore.autoCapitalizationEnabled == true)
        #expect(appStore.autoCorrectionEnabled == true)

        #expect(keyboardStore.toggleAutoCapitalization() == false)
        #expect(keyboardStore.toggleAutoCorrection() == false)

        appStore.refreshAutoCapitalizationFromDefaults()
        appStore.refreshAutoCorrectionFromDefaults()

        #expect(appStore.autoCapitalizationEnabled == false)
        #expect(appStore.autoCorrectionEnabled == false)
        #expect(keyboardStore.isAutoCapitalizationEnabled == false)
        #expect(keyboardStore.isAutoCorrectionEnabled == false)
    }

    @Test func moveHintNudgesOnlyTheInitialLeftmostButtonAcrossReorders() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = AppSettingsStore(defaults: defaults)
        let editor = KeyboardToolbarEditor(
            settingsStore: store,
            defaults: defaults,
            haptics: NoOpHaptics(),
            motion: { KeyboardToolbarMotion(reduceMotion: true) }
        )

        #expect(editor.effects.nudges.isEmpty)

        editor.showMoveHint()
        #expect(editor.effects.nudges == [.settings: 1])

        // Moving the second button into the leftmost slot and back must not change any nudge counts.
        editor.move(.speak, by: -1)
        #expect(editor.layout.startSpaces[.speak] == 0)
        #expect(editor.layout.startSpaces[.settings] == 1)
        #expect(editor.effects.nudges == [.settings: 1])

        editor.move(.speak, by: 1)
        #expect(editor.layout.startSpaces[.settings] == 0)
        #expect(editor.layout.startSpaces[.speak] == 1)
        #expect(editor.effects.nudges == [.settings: 1])
    }

    @Test func moveHintSkipsWhileUserIsInteracting() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = AppSettingsStore(defaults: defaults)
        let editor = KeyboardToolbarEditor(
            settingsStore: store,
            defaults: defaults,
            haptics: NoOpHaptics(),
            motion: { KeyboardToolbarMotion(reduceMotion: true) }
        )

        editor.tapButton(.speak, atSpace: 1)
        editor.showMoveHint()
        #expect(editor.effects.nudges.isEmpty)

        editor.tapBackground()
        editor.beginDrag()
        editor.showMoveHint()
        #expect(editor.effects.nudges.isEmpty)

        editor.endDrag(.speak, at: .startSpace(1))
        editor.openGallery()
        editor.showMoveHint()
        #expect(editor.effects.nudges.isEmpty)
    }
}

private final class NoOpHaptics: AppHapticsEmitting {
    func emit(_ event: AppHapticEvent) {}
    func light() {}
    func medium() {}
    func selection() {}
    func success() {}
    func warning() {}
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
