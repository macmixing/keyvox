import Foundation
import XCTest
@testable import KeyVoxClips

final class KeyboardRotationTests: XCTestCase {
    func testEmptyStarredOrderContainsScratchAlone() {
        let rotation = KeyboardRotation()

        XCTAssertEqual(rotation.items, [.scratch])
        XCTAssertEqual(rotation.next(after: .scratch), .scratch)
    }

    func testScratchIsAlwaysLast() {
        let a = UUID()
        let b = UUID()
        let c = UUID()

        var order = StarredClipOrder()
        XCTAssertEqual(KeyboardRotation(starredOrder: order).items.last, .scratch)

        order.star(a)
        order.star(b)
        order.star(c)
        XCTAssertEqual(
            KeyboardRotation(starredOrder: order).items,
            [.clip(a), .clip(b), .clip(c), .scratch]
        )

        order.move(c, toIndex: 0)
        XCTAssertEqual(
            KeyboardRotation(starredOrder: order).items,
            [.clip(c), .clip(a), .clip(b), .scratch]
        )

        order.unstar(a)
        XCTAssertEqual(
            KeyboardRotation(starredOrder: order).items,
            [.clip(c), .clip(b), .scratch]
        )
    }

    func testRotationWrapsFromScratchToFirstStarredClip() {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let rotation = KeyboardRotation(starredClipIDs: [a, b, c])

        XCTAssertEqual(rotation.next(after: .clip(a)), .clip(b))
        XCTAssertEqual(rotation.next(after: .clip(b)), .clip(c))
        XCTAssertEqual(rotation.next(after: .clip(c)), .scratch)
        XCTAssertEqual(rotation.next(after: .scratch), .clip(a))
    }

    func testNextForUnknownSelectionFallsBackToScratch() {
        let a = UUID()
        let missing = UUID()
        let rotation = KeyboardRotation(starredClipIDs: [a])

        XCTAssertEqual(rotation.next(after: .clip(missing)), .scratch)
    }

    func testSelectionSurvivesReorder() {
        let a = UUID()
        let b = UUID()
        let c = UUID()

        let previousOrder = StarredClipOrder(clipIDs: [a, b, c])
        let reordered = previousOrder.moving(c, toIndex: 0) // [c, a, b]
        let rotation = KeyboardRotation(starredOrder: reordered)

        let resolved = rotation.resolveSelection(.clip(b), previousOrder: previousOrder)
        XCTAssertEqual(resolved, .clip(b))
        XCTAssertEqual(rotation.next(after: resolved), .scratch)
        XCTAssertEqual(rotation.next(after: .clip(c)), .clip(a))
    }

    func testSelectionAfterUnstarringFirstClipResolvesToReplacement() {
        let a = UUID()
        let b = UUID()
        let c = UUID()

        let previousOrder = StarredClipOrder(clipIDs: [a, b, c])
        let updatedOrder = previousOrder.unstarring(a)
        let rotation = KeyboardRotation(starredOrder: updatedOrder)

        XCTAssertEqual(
            rotation.resolveSelection(.clip(a), previousOrder: previousOrder),
            .clip(b)
        )
    }

    func testSelectionAfterDeletingMiddleClipResolvesToReplacement() {
        let a = UUID()
        let b = UUID()
        let c = UUID()

        let previousOrder = StarredClipOrder(clipIDs: [a, b, c])
        let updatedOrder = previousOrder.removing(b)
        let rotation = KeyboardRotation(starredOrder: updatedOrder)

        XCTAssertEqual(
            rotation.resolveSelection(.clip(b), previousOrder: previousOrder),
            .clip(c)
        )
    }

    func testSelectionAfterUnstarringLastStarredClipResolvesToScratch() {
        let a = UUID()
        let b = UUID()
        let c = UUID()

        let previousOrder = StarredClipOrder(clipIDs: [a, b, c])
        let updatedOrder = previousOrder.unstarring(c)
        let rotation = KeyboardRotation(starredOrder: updatedOrder)

        XCTAssertEqual(
            rotation.resolveSelection(.clip(c), previousOrder: previousOrder),
            .scratch
        )
    }

    func testSelectionAfterDeletingOnlyStarredClipResolvesToScratch() {
        let a = UUID()

        let previousOrder = StarredClipOrder(clipIDs: [a])
        let updatedOrder = previousOrder.removing(a)
        let rotation = KeyboardRotation(starredOrder: updatedOrder)

        XCTAssertEqual(
            rotation.resolveSelection(.clip(a), previousOrder: previousOrder),
            .scratch
        )
    }

    func testSelectionSurvivesUnstarringOrDeletingDifferentClip() {
        let a = UUID()
        let b = UUID()
        let c = UUID()

        let previousOrder = StarredClipOrder(clipIDs: [a, b, c])
        let updatedOrder = previousOrder.unstarring(a)
        let rotation = KeyboardRotation(starredOrder: updatedOrder)

        XCTAssertEqual(
            rotation.resolveSelection(.clip(b), previousOrder: previousOrder),
            .clip(b)
        )
    }

    func testScratchSelectionRemainsScratchAcrossOrderChanges() {
        let a = UUID()
        let b = UUID()

        let previousOrder = StarredClipOrder(clipIDs: [a, b])
        let updatedOrder = previousOrder.removing(a)
        let rotation = KeyboardRotation(starredOrder: updatedOrder)

        XCTAssertEqual(
            rotation.resolveSelection(.scratch, previousOrder: previousOrder),
            .scratch
        )
    }

    func testSelectionWithoutPreviousOrderResolvesMissingClipToScratch() {
        let a = UUID()
        let deleted = UUID()
        let rotation = KeyboardRotation(starredClipIDs: [a])

        XCTAssertEqual(rotation.resolveSelection(.clip(a)), .clip(a))
        XCTAssertEqual(rotation.resolveSelection(.clip(deleted)), .scratch)
    }

    func testKeyboardRotationItemCodableRoundTrip() throws {
        let id = UUID()
        let items: [KeyboardRotationItem] = [.clip(id), .scratch]

        let data = try JSONEncoder().encode(items)
        let decoded = try JSONDecoder().decode([KeyboardRotationItem].self, from: data)
        XCTAssertEqual(decoded, items)
    }
}
