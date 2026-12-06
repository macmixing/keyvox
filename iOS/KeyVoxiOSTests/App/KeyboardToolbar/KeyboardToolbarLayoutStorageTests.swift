import Foundation
import Testing

struct KeyboardToolbarLayoutStorageTests {
    private func rawValue(_ startSpaces: [String: Int]) throws -> String {
        String(decoding: try JSONEncoder().encode(startSpaces), as: UTF8.self)
    }

    @Test func everyLayoutReadsBackAsItWasSaved() throws {
        let gappy = try #require(KeyboardToolbarLayout(startSpaces: [.settings: 6, .vibes: 2, .lists: 0, .microphone: 8]))
        let smallCircle = try #require(KeyboardToolbarLayout.default.settingMicrophoneStyle(.smallCircle))
        let square = try #require(KeyboardToolbarLayout.default.settingMicrophoneStyle(.square))

        for layout in [KeyboardToolbarLayout.default, .starting(isLeftHanded: true), gappy, smallCircle, square] {
            let saved = KeyboardToolbarLayoutStorage.rawValue(for: layout)
            #expect(KeyboardToolbarLayoutStorage.layout(fromRawValue: saved, isLeftHanded: false) == layout)
        }
    }

    @Test func nothingSavedGivesTheStartingLayoutForTheHandSetting() {
        for isLeftHanded in [false, true] {
            let starting = KeyboardToolbarLayout.starting(isLeftHanded: isLeftHanded)
            #expect(KeyboardToolbarLayoutStorage.layout(fromRawValue: nil, isLeftHanded: isLeftHanded) == starting)
            #expect(KeyboardToolbarLayoutStorage.layout(fromRawValue: "", isLeftHanded: isLeftHanded) == starting)
            #expect(KeyboardToolbarLayoutStorage.layout(fromRawValue: "[1, 2]", isLeftHanded: isLeftHanded) == starting)
        }
    }

    @Test func legacyDictionaryPayloadDefaultsToLargeCircle() throws {
        let saved = try rawValue([
            KeyboardToolbarButton.settings.rawValue: 0,
            KeyboardToolbarButton.speak.rawValue: 1,
            KeyboardToolbarButton.microphone.rawValue: 8,
        ])

        let layout = KeyboardToolbarLayoutStorage.layout(fromRawValue: saved, isLeftHanded: false)

        #expect(layout.microphoneStyle == .largeCircle)
        #expect(layout.startSpaces == [.settings: 0, .speak: 1, .microphone: 8])
    }

    @Test func unknownMicrophoneStyleFallsBackToLargeCircle() {
        let saved = #"{"microphoneStyle":"futureShape","startSpaces":{"microphone":8,"settings":0}}"#

        let layout = KeyboardToolbarLayoutStorage.layout(fromRawValue: saved, isLeftHanded: false)

        #expect(layout.microphoneStyle == .largeCircle)
        #expect(layout.startSpaces == [.settings: 0, .microphone: 8])
    }

    @Test func aButtonThisVersionDoesNotKnowIsLeftOutAndItsSpaceIsEmpty() throws {
        let saved = try rawValue([
            KeyboardToolbarButton.settings.rawValue: 0,
            "aButtonFromALaterVersion": 1,
            KeyboardToolbarButton.speak.rawValue: 2,
            KeyboardToolbarButton.microphone.rawValue: 8,
        ])

        let layout = KeyboardToolbarLayoutStorage.layout(fromRawValue: saved, isLeftHanded: false)

        #expect(layout.startSpaces == [.settings: 0, .speak: 2, .microphone: 8])
        #expect(layout.button(at: 1) == nil)
    }

    @Test func aLayoutThatBreaksTheRulesGivesTheDefaultLayout() throws {
        let missingRequired = try rawValue([
            KeyboardToolbarButton.settings.rawValue: 0,
            KeyboardToolbarButton.speak.rawValue: 1,
        ])
        let overlapping = try rawValue([
            KeyboardToolbarButton.settings.rawValue: 3,
            KeyboardToolbarButton.vibes.rawValue: 2,
            KeyboardToolbarButton.microphone.rawValue: 8,
        ])
        let outside = try rawValue([
            KeyboardToolbarButton.settings.rawValue: 0,
            KeyboardToolbarButton.lists.rawValue: KeyboardToolbarLayout.spaceCount,
            KeyboardToolbarButton.microphone.rawValue: 8,
        ])

        for saved in [missingRequired, overlapping, outside] {
            #expect(KeyboardToolbarLayoutStorage.layout(fromRawValue: saved, isLeftHanded: false) == .default)
        }
    }
}
