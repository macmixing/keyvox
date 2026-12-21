import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct KeyboardToolbarNewButtonsTests {
    private typealias NewButtons = KeyVox_iOS.KeyboardToolbarNewButtons
    private typealias Layout = KeyVox_iOS.KeyboardToolbarLayout
    private typealias Button = KeyVox_iOS.KeyboardToolbarButton

    private func makeDefaults() throws -> (defaults: UserDefaults, suiteName: String) {
        let suiteName = "KeyboardToolbarNewButtonsTests.\(UUID().uuidString)"
        return (try #require(UserDefaults(suiteName: suiteName)), suiteName)
    }

    /// An editor on the Toolbar screen of a device whose saved layout is `layout`, in an update
    /// that adds `added`.
    private func makeEditor(
        defaults: UserDefaults,
        layout: Layout,
        added: Set<Button>
    ) -> KeyboardToolbarEditor {
        let store = AppSettingsStore(defaults: defaults)
        store.keyboardToolbarLayout = layout
        return KeyboardToolbarEditor(
            settingsStore: store,
            defaults: defaults,
            haptics: NoOpHaptics(),
            motion: { KeyboardToolbarMotion(reduceMotion: true) },
            buttonsAddedInThisUpdate: added
        )
    }

    @Test func anAddedButtonIsNewOnlyWhileNotYetShownAndOffTheToolbar() throws {
        let withoutLists = try #require(Layout.default.removing(.lists))
        let added: Set<Button> = [.lists, .speak]

        #expect(NewButtons.newButtons(added: added, shownRawValue: nil, layout: withoutLists) == [.lists])
        #expect(NewButtons.newButtons(added: added, shownRawValue: nil, layout: .default).isEmpty)

        let shown = NewButtons.rawValue(showing: [.lists], in: nil)
        #expect(NewButtons.newButtons(added: added, shownRawValue: shown, layout: withoutLists).isEmpty)
    }

    @Test func savingShownButtonsKeepsOnesThisVersionDoesNotKnow() {
        let shown = NewButtons.rawValue(showing: [.lists], in: "someFutureButton")

        #expect(Set(shown.split(separator: " ").map(String.init)) == ["someFutureButton", Button.lists.rawValue])
    }

    @Test func theFirstVisitMarksNewButtonsAndTheNextVisitOnThatDeviceMarksNone() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let (otherDevice, otherSuiteName) = try makeDefaults()
        defer { otherDevice.removePersistentDomain(forName: otherSuiteName) }
        let layout = try #require(Layout.default.removing(.lists))

        let firstVisit = makeEditor(defaults: defaults, layout: layout, added: [.lists])
        #expect(firstVisit.newButtons.isEmpty)
        firstVisit.screenDidAppear()
        #expect(firstVisit.newButtons == [.lists])
        #expect(NewButtons.newButtons(
            added: [.lists],
            shownRawValue: defaults.string(forKey: UserDefaultsKeys.App.shownNewKeyboardToolbarButtons),
            layout: layout
        ).isEmpty)

        firstVisit.screenDidDisappear()
        #expect(firstVisit.newButtons.isEmpty)

        let nextVisit = makeEditor(defaults: defaults, layout: layout, added: [.lists])
        nextVisit.screenDidAppear()
        #expect(nextVisit.newButtons.isEmpty)

        let otherDeviceVisit = makeEditor(defaults: otherDevice, layout: layout, added: [.lists])
        otherDeviceVisit.screenDidAppear()
        #expect(otherDeviceVisit.newButtons == [.lists])
    }

    @Test func addingANewButtonClearsItsMarkersAndRemovingItDoesNotBringThemBack() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let editor = makeEditor(defaults: defaults, layout: try #require(Layout.default.removing(.lists)), added: [.lists])
        editor.screenDidAppear()
        editor.openGallery()
        editor.chooseGalleryFilter(.new)

        editor.addFromGallery(.lists)

        #expect(editor.layout.contains(.lists))
        #expect(editor.newButtons.isEmpty)
        #expect(editor.galleryFilter == .all)

        editor.remove(.lists)

        #expect(editor.newButtons.isEmpty)
    }

    @Test func clipsIsMarkedNewAndGroupedUnderKeyVox() {
        #expect(NewButtons.addedInThisUpdate == [.clips])
        #expect(Layout.default.contains(.clips) == false)
        #expect(KeyboardToolbarButtonGroup.keyVox.buttons.contains(.clips))
    }

    @Test func typingTogglesAreOffTheDefaultToolbarAndGroupedUnderTyping() {
        #expect(Layout.default.contains(.autoCapitalization) == false)
        #expect(Layout.default.contains(.autoCorrection) == false)
        #expect(KeyboardToolbarButtonGroup.shown == [.dictation, .keyVox, .typing])
        #expect(KeyboardToolbarButtonGroup.typing.buttons == [.autoCapitalization, .autoCorrection])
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
