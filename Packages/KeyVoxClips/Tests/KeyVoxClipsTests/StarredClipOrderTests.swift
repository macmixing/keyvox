import Foundation
import XCTest
@testable import KeyVoxClips

final class StarredClipOrderTests: XCTestCase {
    func testStarringAppendsToEndAndIsIdempotent() {
        let a = UUID()
        let b = UUID()
        let c = UUID()

        var order = StarredClipOrder()
        XCTAssertTrue(order.isEmpty)
        XCTAssertFalse(order.isStarred(a))

        order.star(a)
        order.star(b)
        order.star(c)
        XCTAssertEqual(order.clipIDs, [a, b, c])
        XCTAssertTrue(order.isStarred(a))
        XCTAssertEqual(order.index(of: b), 1)

        // Re-starring an already-starred clip does not duplicate or move it.
        order.star(a)
        XCTAssertEqual(order.clipIDs, [a, b, c])
        XCTAssertEqual(order.count, 3)
    }

    func testUnstarringAndDeletingRemoveIDPreservingRelativeOrder() {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let d = UUID()
        let unstarred = UUID()

        var order = StarredClipOrder(clipIDs: [a, b, c, d])

        order.unstar(b)
        XCTAssertEqual(order.clipIDs, [a, c, d])
        XCTAssertFalse(order.isStarred(b))

        order.remove(c)
        XCTAssertEqual(order.clipIDs, [a, d])
        XCTAssertFalse(order.isStarred(c))

        // Removing an unstarred ID is a no-op.
        order.unstar(unstarred)
        order.remove(unstarred)
        XCTAssertEqual(order.clipIDs, [a, d])
    }

    func testNoLimitOnStarredClips() {
        let ids = (0..<150).map { _ in UUID() }
        var order = StarredClipOrder()
        for id in ids {
            order.star(id)
        }

        XCTAssertEqual(order.count, 150)
        XCTAssertEqual(order.clipIDs, ids)
    }

    func testReorderingByIndexSetMovesIDs() {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let d = UUID()
        let initial = StarredClipOrder(clipIDs: [a, b, c, d])

        // Move first forward
        XCTAssertEqual(
            initial.moving(fromOffsets: IndexSet(integer: 0), toOffset: 3).clipIDs,
            [b, c, a, d]
        )

        // Move first to end
        XCTAssertEqual(
            initial.moving(fromOffsets: IndexSet(integer: 0), toOffset: 4).clipIDs,
            [b, c, d, a]
        )

        // Move last to start
        XCTAssertEqual(
            initial.moving(fromOffsets: IndexSet(integer: 3), toOffset: 0).clipIDs,
            [d, a, b, c]
        )

        // Move multiple non-contiguous items
        XCTAssertEqual(
            initial.moving(fromOffsets: IndexSet([0, 2]), toOffset: 4).clipIDs,
            [b, d, a, c]
        )

        // Move to same position is a no-op
        XCTAssertEqual(
            initial.moving(fromOffsets: IndexSet(integer: 1), toOffset: 1).clipIDs,
            [a, b, c, d]
        )
        XCTAssertEqual(
            initial.moving(fromOffsets: IndexSet(integer: 1), toOffset: 2).clipIDs,
            [a, b, c, d]
        )

        // Out-of-bounds source is a no-op
        XCTAssertEqual(
            initial.moving(fromOffsets: IndexSet(integer: 99), toOffset: 0).clipIDs,
            [a, b, c, d]
        )
    }

    func testReorderingByClipIDMovesID() {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let unknown = UUID()
        let initial = StarredClipOrder(clipIDs: [a, b, c])

        XCTAssertEqual(initial.moving(a, toIndex: 2).clipIDs, [b, c, a])
        XCTAssertEqual(initial.moving(c, toIndex: 0).clipIDs, [c, a, b])
        XCTAssertEqual(initial.moving(b, toIndex: 99).clipIDs, [a, c, StarredClipOrder.scratchID, b])
        XCTAssertEqual(initial.moving(b, toIndex: -5).clipIDs, [b, a, c])
        XCTAssertEqual(initial.moving(unknown, toIndex: 0).clipIDs, [a, b, c])
    }

    func testEditingClipPropertiesNeverChangesStarredOrder() {
        let now = Date(timeIntervalSince1970: 1_765_000_000)
        var first = Clip(text: "one", shape: .circle, color: .red, createdAt: now)
        let second = Clip(text: "two", shape: .square, color: .blue, createdAt: now)
        let third = Clip(text: "three", shape: .triangle, color: .green, createdAt: now)

        let order = StarredClipOrder(clipIDs: [second.id, first.id, third.id])

        first.text = "  edited\nmultiline text  "
        first.shape = .cloud
        first.color = .purple
        first.modifiedAt = now.addingTimeInterval(600)

        let orderedClips = order.orderedClips(from: [first, second, third])
        XCTAssertEqual(orderedClips.map(\.id), [second.id, first.id, third.id])
        XCTAssertEqual(orderedClips[1].text, "  edited\nmultiline text  ")
        XCTAssertEqual(orderedClips[1].shape, .cloud)
        XCTAssertEqual(orderedClips[1].color, .purple)
    }

    func testInitializerAndDecodingDeduplicateIDsPreservingFirstOccurrence() throws {
        let a = UUID()
        let b = UUID()
        let order = StarredClipOrder(clipIDs: [a, b, a, b])
        XCTAssertEqual(order.clipIDs, [a, b])

        let json = """
        {"clipIDs":["\(a.uuidString)","\(b.uuidString)","\(a.uuidString)"]}
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(StarredClipOrder.self, from: json)
        XCTAssertEqual(decoded.clipIDs, [a, b])
    }

    func testArrangingFollowsNamedOrderKeepingUnnamedClipsAndDroppingUnstarredOnes() {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let d = UUID()
        let unstarred = UUID()
        let order = StarredClipOrder(clipIDs: [a, b, c, d])

        XCTAssertEqual(order.arranged(as: [d, unstarred, b, d]).clipIDs, [d, b, a, c])
        XCTAssertEqual(order.arranged(as: [c, a, d, b]).clipIDs, [c, a, d, b])
        XCTAssertEqual(order.arranged(as: []), order)
        XCTAssertEqual(StarredClipOrder().arranged(as: [a, b]), StarredClipOrder())
    }
}
