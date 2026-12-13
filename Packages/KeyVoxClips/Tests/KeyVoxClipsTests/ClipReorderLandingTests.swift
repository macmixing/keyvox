import XCTest
@testable import KeyVoxClips

final class ClipReorderLandingTests: XCTestCase {
    private let step = 50.0

    private func landing(liftedIndex: Int, offset: Double, count: Int = 5) -> ClipReorderLanding {
        ClipReorderLanding(count: count, liftedIndex: liftedIndex, step: step, offset: offset)
    }

    func testDestinationMovesByWholeStepsRoundedToTheNearest() {
        XCTAssertEqual(landing(liftedIndex: 2, offset: 0).destination, 2)
        XCTAssertEqual(landing(liftedIndex: 2, offset: step * 0.4).destination, 2)
        XCTAssertEqual(landing(liftedIndex: 2, offset: step * 0.6).destination, 3)
        XCTAssertEqual(landing(liftedIndex: 2, offset: -step * 1.6).destination, 0)
        XCTAssertEqual(landing(liftedIndex: 2, offset: step * 2).destination, 4)
    }

    func testDestinationStaysInsideTheList() {
        XCTAssertEqual(landing(liftedIndex: 1, offset: -step * 10).destination, 0)
        XCTAssertEqual(landing(liftedIndex: 1, offset: step * 10).destination, 4)
        XCTAssertEqual(landing(liftedIndex: 0, offset: step * 3, count: 1).destination, 0)
    }

    func testDestinationStaysPutWithoutAStep() {
        let landing = ClipReorderLanding(count: 3, liftedIndex: 1, step: 0, offset: 80)
        XCTAssertEqual(landing.destination, 1)
    }

    func testLiftedClipFollowsTheDragAndPassedClipsMakeRoom() {
        let down = landing(liftedIndex: 1, offset: step * 2.2)
        XCTAssertEqual(down.destination, 3)
        XCTAssertEqual((0..<5).map(down.offset(at:)), [0, step * 2.2, -step, -step, 0])

        let up = landing(liftedIndex: 3, offset: -step * 2)
        XCTAssertEqual(up.destination, 1)
        XCTAssertEqual((0..<5).map(up.offset(at:)), [0, step, step, -step * 2, 0])
    }

    func testNoClipMovesAsideUntilTheLiftedClipPassesOne() {
        let landing = landing(liftedIndex: 2, offset: step * 0.3)
        XCTAssertEqual((0..<5).map(landing.offset(at:)), [0, 0, step * 0.3, 0, 0])
    }
}
