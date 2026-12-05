import Foundation
import Testing

struct KeyboardToolbarLayoutStorageTests {
    private func rawValue(_ startSpaces: [String: Int]) throws -> String {
        String(decoding: try JSONEncoder().encode(startSpaces), as: UTF8.self)
    }

    @Test func everyLayoutReadsBackAsItWasSaved() throws {
        let gappy = try #require(KeyboardToolbarLayout(startSpaces: [.settings: 6, .vibes: 2, .lists: 0]))

        for layout in [KeyboardToolbarLayout.default, gappy] {
            let saved = KeyboardToolbarLayoutStorage.rawValue(for: layout)
            #expect(KeyboardToolbarLayoutStorage.layout(fromRawValue: saved) == layout)
        }
    }

    @Test func equalLayoutsAreSavedAsEqualText() throws {
        let one = try #require(KeyboardToolbarLayout(startSpaces: [.settings: 0, .speak: 1, .lists: 2, .capsLock: 3]))
        let other = try #require(KeyboardToolbarLayout(startSpaces: [.capsLock: 3, .lists: 2, .speak: 1, .settings: 0]))

        #expect(KeyboardToolbarLayoutStorage.rawValue(for: one) == KeyboardToolbarLayoutStorage.rawValue(for: other))
    }

    @Test func nothingSavedGivesTheDefaultLayout() {
        #expect(KeyboardToolbarLayoutStorage.layout(fromRawValue: nil) == .default)
        #expect(KeyboardToolbarLayoutStorage.layout(fromRawValue: "") == .default)
        #expect(KeyboardToolbarLayoutStorage.layout(fromRawValue: "[1, 2]") == .default)
    }

    @Test func aButtonThisVersionDoesNotKnowIsLeftOutAndItsSpaceIsEmpty() throws {
        let saved = try rawValue([
            KeyboardToolbarButton.settings.rawValue: 0,
            "aButtonFromALaterVersion": 1,
            KeyboardToolbarButton.speak.rawValue: 2,
        ])

        let layout = KeyboardToolbarLayoutStorage.layout(fromRawValue: saved)

        #expect(layout.startSpaces == [.settings: 0, .speak: 2])
        #expect(layout.button(at: 1) == nil)
    }

    @Test func aLayoutThatBreaksTheRulesGivesTheDefaultLayout() throws {
        let missingRequired = try rawValue([KeyboardToolbarButton.speak.rawValue: 0])
        let overlapping = try rawValue([
            KeyboardToolbarButton.settings.rawValue: 3,
            KeyboardToolbarButton.vibes.rawValue: 2,
        ])
        let outside = try rawValue([
            KeyboardToolbarButton.settings.rawValue: 0,
            KeyboardToolbarButton.lists.rawValue: KeyboardToolbarLayout.spaceCount,
        ])

        for saved in [missingRequired, overlapping, outside] {
            #expect(KeyboardToolbarLayoutStorage.layout(fromRawValue: saved) == .default)
        }
    }

    @Test func theKeyboardReadsTheLayoutTheAppSaved() throws {
        let suiteName = "KeyboardToolbarLayoutStorageTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let layout = try #require(KeyboardToolbarLayout(startSpaces: [.settings: 7, .speak: 0]))

        #expect(KeyboardAppSettingsStore(defaults: defaults).toolbarLayout == .default)

        defaults.set(KeyboardToolbarLayoutStorage.rawValue(for: layout), forKey: UserDefaultsKeys.keyboardToolbarLayout)

        #expect(KeyboardAppSettingsStore(defaults: defaults).toolbarLayout == layout)
    }
}
