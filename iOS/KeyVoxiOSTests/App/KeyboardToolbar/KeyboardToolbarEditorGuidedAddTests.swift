import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct KeyboardToolbarEditorGuidedAddTests {
    private typealias Layout = KeyVox_iOS.KeyboardToolbarLayout

    private func makeDefaults() throws -> (defaults: UserDefaults, suiteName: String) {
        let suiteName = "KeyboardToolbarEditorGuidedAddTests.\(UUID().uuidString)"
        return (try #require(UserDefaults(suiteName: suiteName)), suiteName)
    }

    /// An editor on the Toolbar screen of a device whose saved layout is `layout`, with its store.
    private func makeEditor(
        defaults: UserDefaults,
        layout: Layout
    ) -> (editor: KeyboardToolbarEditor, store: AppSettingsStore) {
        let store = AppSettingsStore(defaults: defaults)
        store.keyboardToolbarLayout = layout
        let editor = KeyboardToolbarEditor(
            settingsStore: store,
            defaults: defaults,
            haptics: NoOpHaptics(),
            motion: { KeyboardToolbarMotion(reduceMotion: true) },
            buttonsAddedInThisUpdate: []
        )
        return (editor, store)
    }

    @Test func aFullToolbarWaitsForTheButtonToReplaceThroughEveryOtherTap() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let (editor, store) = makeEditor(defaults: defaults, layout: .default)
        let listsSpace = try #require(Layout.default.startSpaces[.lists])

        editor.addGuided(.clips)
        #expect(editor.replacement == .clips)
        #expect(editor.isReplacementGuided)

        editor.tapBackground()
        editor.tapButton(.settings, atSpace: try #require(Layout.default.startSpaces[.settings]))
        editor.tapButton(.microphone, atSpace: try #require(Layout.default.startSpaces[.microphone]))
        #expect(editor.replacement == .clips)
        #expect(editor.isReplacementGuided)
        #expect(editor.layout == .default)
        #expect(store.keyboardToolbarLayout == .default)

        editor.tapButton(.lists, atSpace: listsSpace)
        #expect(editor.replacement == nil)
        #expect(editor.isReplacementGuided == false)
        #expect(editor.layout.startSpaces[.clips] == listsSpace)
        #expect(editor.layout.contains(.lists) == false)
        #expect(editor.selection == .clips)
        #expect(store.keyboardToolbarLayout == editor.layout)
    }

    @Test func cancelAndLeavingTheScreenEndTheRequestWithTheLayoutUnchanged() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let (editor, store) = makeEditor(defaults: defaults, layout: .default)

        editor.addGuided(.clips)
        editor.cancelReplacing()
        #expect(editor.replacement == nil)
        #expect(editor.isReplacementGuided == false)

        editor.addGuided(.clips)
        editor.screenDidDisappear()
        #expect(editor.replacement == nil)
        #expect(editor.isReplacementGuided == false)
        #expect(store.keyboardToolbarLayout == .default)
    }

    @Test func anEmptySpaceTakesTheButtonAndSelectsIt() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let layout = try #require(Layout.default.removing(.lists))
        let firstEmptySpace = try #require(layout.emptySpaces.first)
        let (editor, store) = makeEditor(defaults: defaults, layout: layout)

        editor.addGuided(.clips)

        #expect(editor.replacement == nil)
        #expect(editor.layout.startSpaces[.clips] == firstEmptySpace)
        #expect(editor.layout.removing(.clips) == layout)
        #expect(editor.selection == .clips)
        #expect(store.keyboardToolbarLayout == editor.layout)
    }

    @Test func aButtonAlreadyOnTheToolbarIsSelectedWhereItIs() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let listsSpace = try #require(Layout.default.startSpaces[.lists])
        let layout = try #require(Layout.default.replacingButton(at: listsSpace, with: .clips))
        let (editor, store) = makeEditor(defaults: defaults, layout: layout)

        editor.addGuided(.clips)

        #expect(editor.replacement == nil)
        #expect(editor.layout == layout)
        #expect(editor.selection == .clips)
        #expect(store.keyboardToolbarLayout == layout)
    }

    @Test func aFullLayoutFromAnotherDeviceKeepsTheRequestWaiting() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let (editor, store) = makeEditor(defaults: defaults, layout: .default)
        let listsSpace = try #require(Layout.default.startSpaces[.lists])
        let synced = try #require(Layout.default.replacingButton(at: listsSpace, with: .autoCorrection))

        editor.addGuided(.clips)
        store.keyboardToolbarLayout = synced
        await Task.yield()
        await Task.yield()

        #expect(editor.layout == synced)
        #expect(editor.replacement == .clips)
        #expect(editor.isReplacementGuided)
        #expect(store.keyboardToolbarLayout == synced)
    }

    @Test func aLayoutFromAnotherDeviceThatBringsTheButtonEndsTheRequest() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let (editor, store) = makeEditor(defaults: defaults, layout: .default)
        let listsSpace = try #require(Layout.default.startSpaces[.lists])
        let synced = try #require(Layout.default.replacingButton(at: listsSpace, with: .clips))

        editor.addGuided(.clips)
        store.keyboardToolbarLayout = synced
        await Task.yield()
        await Task.yield()

        #expect(editor.layout == synced)
        #expect(editor.replacement == nil)
        #expect(editor.isReplacementGuided == false)
        #expect(editor.selection == .clips)
        #expect(store.keyboardToolbarLayout == synced)
    }

    @Test func aLayoutFromAnotherDeviceWithAnEmptySpaceTakesTheButton() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let (editor, store) = makeEditor(defaults: defaults, layout: .default)
        let synced = try #require(Layout.default.removing(.lists))

        editor.addGuided(.clips)
        store.keyboardToolbarLayout = synced
        await Task.yield()
        await Task.yield()

        #expect(editor.replacement == nil)
        #expect(editor.layout.removing(.clips) == synced)
        #expect(editor.selection == .clips)
        #expect(store.keyboardToolbarLayout == editor.layout)
    }

    @Test func aReplacementChosenInTheGalleryStillEndsOnATapElsewhere() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let (editor, store) = makeEditor(defaults: defaults, layout: .default)

        editor.openGallery()
        editor.addFromGallery(.clips)
        #expect(editor.replacement == .clips)
        #expect(editor.isReplacementGuided == false)

        editor.tapBackground()
        #expect(editor.replacement == nil)
        #expect(store.keyboardToolbarLayout == .default)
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
