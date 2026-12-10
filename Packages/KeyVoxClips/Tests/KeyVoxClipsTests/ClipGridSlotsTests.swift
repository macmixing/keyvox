import XCTest
@testable import KeyVoxClips

final class ClipGridSlotsTests: XCTestCase {
    private let leading = ClipGridSlots(columns: 2, leadsFullWidth: true)
    private let plain = ClipGridSlots(columns: 2, leadsFullWidth: false)
    private let single = ClipGridSlots(columns: 1, leadsFullWidth: true)

    func testARunThatLeadsFullWidthHasItsFirstClipAloneThenPairs() {
        XCTAssertEqual(leading.slot(at: 0), .init(row: 0, column: 0, fillsRow: true))
        XCTAssertEqual(leading.slot(at: 1), .init(row: 1, column: 0, fillsRow: false))
        XCTAssertEqual(leading.slot(at: 2), .init(row: 1, column: 1, fillsRow: false))
        XCTAssertEqual(leading.slot(at: 3), .init(row: 2, column: 0, fillsRow: false))
        XCTAssertEqual(leading.slot(at: 6), .init(row: 3, column: 1, fillsRow: false))
    }

    func testAPlainRunIsPairsFromItsFirstClip() {
        XCTAssertEqual(plain.slot(at: 0), .init(row: 0, column: 0, fillsRow: false))
        XCTAssertEqual(plain.slot(at: 1), .init(row: 0, column: 1, fillsRow: false))
        XCTAssertEqual(plain.slot(at: 2), .init(row: 1, column: 0, fillsRow: false))
    }

    func testOneColumnPutsEveryClipOnARowOfItsOwn() {
        for index in 0..<4 {
            XCTAssertEqual(single.slot(at: index), .init(row: index, column: 0, fillsRow: true))
        }
        XCTAssertEqual(single.rowCount(for: 4), 4)
    }

    func testRowCountKeepsTheEmptyHalfOfALastRow() {
        XCTAssertEqual(leading.rowCount(for: 0), 0)
        XCTAssertEqual(leading.rowCount(for: 1), 1)
        XCTAssertEqual(leading.rowCount(for: 2), 2)
        XCTAssertEqual(leading.rowCount(for: 3), 2)
        XCTAssertEqual(leading.rowCount(for: 7), 4)
        XCTAssertEqual(plain.rowCount(for: 3), 2)
        XCTAssertEqual(plain.rowCount(for: 4), 2)
    }

    func testIndexIsTheClipWhoseSlotIsAtARowAndColumn() {
        for slots in [leading, plain, single] {
            for index in 0..<7 {
                let slot = slots.slot(at: index)
                XCTAssertEqual(slots.index(row: slot.row, column: slot.column, count: 7), index)
            }
        }
    }

    func testIndexStaysInsideTheRun() {
        XCTAssertEqual(leading.index(row: -2, column: 1, count: 5), 0)
        XCTAssertEqual(leading.index(row: 0, column: 1, count: 5), 0)
        XCTAssertEqual(leading.index(row: 9, column: 0, count: 5), 4)
        // The empty half of a last row lands on the run's last clip.
        XCTAssertEqual(leading.index(row: 1, column: 1, count: 2), 1)
        XCTAssertEqual(single.index(row: 2, column: 1, count: 5), 2)
        XCTAssertEqual(plain.index(row: 0, column: 0, count: 0), 0)
    }
}
