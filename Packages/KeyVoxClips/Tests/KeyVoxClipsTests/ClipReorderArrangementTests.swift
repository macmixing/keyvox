import XCTest
@testable import KeyVoxClips

final class ClipReorderArrangementTests: XCTestCase {
    private func places(liftedIndex: Int, destination: Int, count: Int = 5) -> [Int] {
        let arrangement = ClipReorderArrangement(count: count, liftedIndex: liftedIndex, destination: destination)
        return (0..<count).map(arrangement.place(of:))
    }

    func testAClipThatStaysPutMovesNothing() {
        XCTAssertEqual(places(liftedIndex: 2, destination: 2), [0, 1, 2, 3, 4])
    }

    func testClipsPassedOnTheWayDownMoveUpOnePlace() {
        XCTAssertEqual(places(liftedIndex: 1, destination: 3), [0, 3, 1, 2, 4])
    }

    func testClipsPassedOnTheWayUpMoveDownOnePlace() {
        XCTAssertEqual(places(liftedIndex: 3, destination: 0), [1, 2, 3, 0, 4])
    }

    func testEveryPlaceIsTakenOnce() {
        for lifted in 0..<5 {
            for destination in 0..<5 {
                XCTAssertEqual(places(liftedIndex: lifted, destination: destination).sorted(), Array(0..<5))
            }
        }
    }

    func testDestinationStaysInsideTheRun() {
        XCTAssertEqual(ClipReorderArrangement(count: 3, liftedIndex: 1, destination: 9).destination, 2)
        XCTAssertEqual(ClipReorderArrangement(count: 3, liftedIndex: 1, destination: -4).destination, 0)
        XCTAssertEqual(ClipReorderArrangement(count: 0, liftedIndex: 0, destination: 2).destination, 0)
    }
}
