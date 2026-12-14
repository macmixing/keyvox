import XCTest
import KeyVoxClips

final class ClipFilterTests: XCTestCase {
    private let redCircle = ClipLook(shape: .circle, color: .red)
    private let blueCircle = ClipLook(shape: .circle, color: .blue)
    private let redLeaf = ClipLook(shape: .leaf, color: .red)

    func testTogglingAndReplacingSelectionsMatchesBothWhenPresent() {
        var filter = ClipFilter()
        let looks = [redCircle, blueCircle, redLeaf]
        XCTAssertFalse(filter.isActive)
        XCTAssertEqual(looks.filter(filter.matches), looks)
        filter.toggle(.red)
        XCTAssertEqual(looks.filter(filter.matches), [redCircle, redLeaf])
        filter.toggle(.circle)
        XCTAssertEqual(looks.filter(filter.matches), [redCircle])
        filter.toggle(.blue)
        XCTAssertEqual(looks.filter(filter.matches), [blueCircle])
        filter.toggle(.blue)
        XCTAssertEqual(looks.filter(filter.matches), [redCircle, blueCircle])
        filter.toggle(.leaf)
        XCTAssertEqual(looks.filter(filter.matches), [redLeaf])
        filter.toggle(.leaf)
        XCTAssertFalse(filter.isActive)
    }

    func testAvailabilityIgnoresOwnPickAndFollowsDeclarationOrder() {
        let options = ClipFilterOptions([blueCircle, redLeaf, redCircle, redLeaf])
        let both = ClipFilter(color: .red, shape: .circle)
        XCTAssertEqual(options.colors(for: both), [.red, .blue])
        XCTAssertEqual(options.shapes(for: both), [.circle, .leaf])
        XCTAssertEqual(options.colors(for: ClipFilter(shape: .leaf)), [.red])
        XCTAssertEqual(options.shapes(for: ClipFilter(color: .blue)), [.circle])
        XCTAssertEqual(options.reconciled(both), both)
    }

    func testMissingSelectionsAndSeparatedPair() {
        let both = ClipFilter(color: .red, shape: .circle)
        XCTAssertEqual(ClipFilterOptions([blueCircle]).reconciled(both), ClipFilter(shape: .circle))
        XCTAssertEqual(ClipFilterOptions([redLeaf]).reconciled(both), ClipFilter(color: .red))
        XCTAssertEqual(ClipFilterOptions([redLeaf, blueCircle]).reconciled(both), ClipFilter())
        XCTAssertEqual(ClipFilterOptions([redLeaf]).reconciled(ClipFilter(shape: .circle)), ClipFilter())
        let empty = ClipFilterOptions([])
        XCTAssertTrue(empty.isEmpty)
        XCTAssertEqual(empty.reconciled(both), ClipFilter())
        XCTAssertTrue(empty.colors(for: both).isEmpty)
        XCTAssertTrue(empty.shapes(for: both).isEmpty)
    }
}
