import Testing
@testable import KeyVox_iOS

struct KeyboardToolbarGallerySearchTests {
    private typealias Search = KeyVox_iOS.KeyboardToolbarGallerySearch
    private typealias Button = KeyVox_iOS.KeyboardToolbarButton

    private let entries: [Search.Entry] = [
        Search.Entry(button: .settings, name: "Alpha", otherText: ["opens things", "group one"]),
        Search.Entry(button: .speak, name: "Beta", otherText: ["reads to you", "group two"]),
        Search.Entry(button: .dictionary, name: "Alphabet", otherText: ["your words", "group one"]),
        Search.Entry(button: .lists, name: "Zeta beta", otherText: ["tidy", "group two"]),
        Search.Entry(button: .vibes, name: "Gamma", otherText: ["style", "beta group"]),
    ]

    @Test func noTextShowsEveryButtonInCatalogOrder() {
        #expect(Search.results(for: "", in: entries) == entries.map(\.button))
        #expect(Search.results(for: "  ", in: entries) == entries.map(\.button))
    }

    @Test func namesThatStartWithTheTextComeFirstThenNamesThatContainItThenTheRest() {
        #expect(Search.results(for: "beta", in: entries) == [Button.speak, .lists, .vibes])
    }

    @Test func matchesIgnoreCaseAndKeepCatalogOrder() {
        #expect(Search.results(for: "ALPHA", in: entries) == [Button.settings, .dictionary])
        #expect(Search.results(for: "Group One", in: entries) == [Button.settings, .dictionary])
    }

    @Test func descriptionAndSearchWordsMatch() {
        #expect(Search.results(for: "words", in: entries) == [Button.dictionary])
        #expect(Search.results(for: "nothing like it", in: entries).isEmpty)
    }
}
