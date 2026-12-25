import KeyVoxCore
import XCTest
@testable import KeyVox

@MainActor
final class DictionaryEntryListTests: XCTestCase {
    private let entries = (0..<3).map { _ in DictionaryEntry(phrase: UUID().uuidString) }

    func testNewCallbacksDoNotRebuildTheList() {
        XCTAssertEqual(
            makeList(entries: entries, onEdit: { _ in }),
            makeList(entries: entries, onEdit: { _ in XCTFail("Comparing lists must not run callbacks") })
        )
    }

    func testChangedWordsRebuildTheList() {
        var editedEntries = entries
        editedEntries[1].phrase = UUID().uuidString

        for changedEntries in [
            editedEntries,
            Array(entries.dropLast()),
            entries + [DictionaryEntry(phrase: UUID().uuidString)],
            Array(entries.reversed())
        ] {
            XCTAssertNotEqual(makeList(entries: entries), makeList(entries: changedEntries))
        }
    }

    func testChangedSortOrderRebuildsTheList() {
        XCTAssertNotEqual(
            makeList(entries: entries, sortMode: .alphabetical),
            makeList(entries: entries, sortMode: .recentlyAdded)
        )
    }

    func testAssistiveTechnologiesGetEveryRow() {
        XCTAssertTrue(DictionaryEntryList.buildsEveryRow(voiceOver: true, switchControl: false))
        XCTAssertTrue(DictionaryEntryList.buildsEveryRow(voiceOver: false, switchControl: true))
    }

    private func makeList(
        entries: [DictionaryEntry],
        sortMode: DictionarySortMode = .alphabetical,
        onEdit: @escaping (DictionaryEntry) -> Void = { _ in }
    ) -> DictionaryEntryList {
        DictionaryEntryList(entries: entries, sortMode: sortMode, onEdit: onEdit, onDelete: { _ in })
    }
}
