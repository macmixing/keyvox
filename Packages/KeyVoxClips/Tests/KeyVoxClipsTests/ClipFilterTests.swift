import XCTest
import KeyVoxClips

final class ClipFilterTests: XCTestCase {
    private let redCircle = ClipLook(shape: .circle, color: .red)
    private let blueCircle = ClipLook(shape: .circle, color: .blue)
    private let redGhost = ClipLook(shape: .ghost, color: .red)

    func testTogglingAndReplacingSelectionsMatchesBothWhenPresent() {
        var filter = ClipFilter()
        let looks = [redCircle, blueCircle, redGhost]
        XCTAssertFalse(filter.isActive)
        XCTAssertEqual(looks.filter(filter.matches), looks)
        filter.toggle(.red)
        XCTAssertEqual(looks.filter(filter.matches), [redCircle, redGhost])
        filter.toggle(.circle)
        XCTAssertEqual(looks.filter(filter.matches), [redCircle])
        filter.toggle(.blue)
        XCTAssertEqual(looks.filter(filter.matches), [blueCircle])
        filter.toggle(.blue)
        XCTAssertEqual(looks.filter(filter.matches), [redCircle, blueCircle])
        filter.toggle(.ghost)
        XCTAssertEqual(looks.filter(filter.matches), [redGhost])
        filter.toggle(.ghost)
        XCTAssertFalse(filter.isActive)
    }

    func testAvailabilityIgnoresOwnPickAndFollowsDeclarationOrder() {
        let options = ClipFilterOptions([blueCircle, redGhost, redCircle, redGhost])
        let both = ClipFilter(color: .red, shape: .circle)
        XCTAssertEqual(options.colors(for: both), [.red, .blue])
        XCTAssertEqual(options.shapes(for: both), [.circle, .ghost])
        XCTAssertEqual(options.colors(for: ClipFilter(shape: .ghost)), [.red])
        XCTAssertEqual(options.shapes(for: ClipFilter(color: .blue)), [.circle])
        XCTAssertEqual(options.reconciled(both), both)
    }

    func testMissingSelectionsAndSeparatedPair() {
        let both = ClipFilter(color: .red, shape: .circle)
        XCTAssertEqual(ClipFilterOptions([blueCircle]).reconciled(both), ClipFilter(shape: .circle))
        XCTAssertEqual(ClipFilterOptions([redGhost]).reconciled(both), ClipFilter(color: .red))
        XCTAssertEqual(ClipFilterOptions([redGhost, blueCircle]).reconciled(both), ClipFilter())
        XCTAssertEqual(ClipFilterOptions([redGhost]).reconciled(ClipFilter(shape: .circle)), ClipFilter())
        let empty = ClipFilterOptions([])
        XCTAssertTrue(empty.isEmpty)
        XCTAssertEqual(empty.reconciled(both), ClipFilter())
        XCTAssertTrue(empty.colors(for: both).isEmpty)
        XCTAssertTrue(empty.shapes(for: both).isEmpty)
    }
}
