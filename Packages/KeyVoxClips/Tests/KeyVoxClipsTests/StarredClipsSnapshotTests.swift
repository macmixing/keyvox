import Foundation
import XCTest
@testable import KeyVoxClips

final class StarredClipsSnapshotTests: XCTestCase {
    func testSnapshotBuildsInStarredOrderIgnoringUnstarredAndMissingClips() {
        let now = Date(timeIntervalSince1970: 1_765_000_000)
        let first = Clip(text: "first", shape: .circle, color: .red, createdAt: now)
        let second = Clip(text: "second", shape: .moon, color: .cyan, createdAt: now)
        let unstarred = Clip(text: "unstarred", shape: .bolt, color: .orange, createdAt: now)
        let missingID = UUID()

        let order = StarredClipOrder(clipIDs: [second.id, missingID, first.id])
        let snapshot = StarredClipsSnapshot(
            clips: [first, unstarred, second],
            starredOrder: order
        )

        XCTAssertEqual(snapshot.formatVersion, StarredClipsSnapshot.currentFormatVersion)
        XCTAssertEqual(
            snapshot.clips,
            [
                StarredClipSnapshotItem(clip: second),
                StarredClipSnapshotItem(clip: first),
            ]
        )
        XCTAssertEqual(snapshot.starredOrder, StarredClipOrder(clipIDs: [second.id, first.id]))
    }

    func testSnapshotCodableRoundTripPreservesVersionOrderAndExactText() throws {
        let first = StarredClipSnapshotItem(
            id: UUID(),
            text: "  Hello\nWorld  ",
            shape: .flame,
            color: .orange
        )
        let second = StarredClipSnapshotItem(
            id: UUID(),
            text: "🎉\r\n  trailing\t",
            shape: .cloud,
            color: .purple
        )
        let snapshot = StarredClipsSnapshot(clips: [first, second])

        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(StarredClipsSnapshot.self, from: data)

        XCTAssertEqual(decoded, snapshot)
        XCTAssertEqual(decoded.formatVersion, 1)
        XCTAssertEqual(decoded.clips.map(\.id), [first.id, second.id])
        XCTAssertEqual(decoded.clips[0].text, "  Hello\nWorld  ")
        XCTAssertEqual(decoded.clips[1].text, "🎉\r\n  trailing\t")
    }

    func testSnapshotJSONContainsOnlyVersionAndMinimalClipFields() throws {
        let timestamp = Date(timeIntervalSince1970: 1_765_123_456)
        let clip = Clip(
            text: "exact text\nline 2",
            shape: .drop,
            color: .mint,
            createdAt: timestamp,
            modifiedAt: timestamp.addingTimeInterval(120)
        )
        let snapshot = StarredClipsSnapshot(
            clips: [clip],
            starredOrder: StarredClipOrder(clipIDs: [clip.id])
        )

        let data = try JSONEncoder().encode(snapshot)
        let rawObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(Set(rawObject.keys), ["formatVersion", "clips"])
        XCTAssertEqual(rawObject["formatVersion"] as? Int, 1)

        let rawClips = try XCTUnwrap(rawObject["clips"] as? [[String: Any]])
        XCTAssertEqual(rawClips.count, 1)
        XCTAssertEqual(Set(rawClips[0].keys), ["id", "text", "shape", "color"])
        XCTAssertEqual(rawClips[0]["id"] as? String, clip.id.uuidString)
        XCTAssertEqual(rawClips[0]["text"] as? String, "exact text\nline 2")
        XCTAssertEqual(rawClips[0]["shape"] as? String, "drop")
        XCTAssertEqual(rawClips[0]["color"] as? String, "mint")
    }

    func testSnapshotFeedsKeyboardRotation() {
        let a = StarredClipSnapshotItem(id: UUID(), text: "a", shape: .circle, color: .red)
        let b = StarredClipSnapshotItem(id: UUID(), text: "b", shape: .square, color: .blue)
        let snapshot = StarredClipsSnapshot(clips: [a, b])

        let rotation = KeyboardRotation(starredOrder: snapshot.starredOrder)
        XCTAssertEqual(rotation.items, [.clip(a.id), .clip(b.id), .scratch])
        XCTAssertEqual(rotation.next(after: .scratch), .clip(a.id))
    }

    func testSnapshotDeduplicatesClipIDsOnInitAndDecodePreservingFirstOccurrence() throws {
        let sharedID = UUID()
        let otherID = UUID()
        let first = StarredClipSnapshotItem(id: sharedID, text: "first", shape: .circle, color: .red)
        let conflicting = StarredClipSnapshotItem(id: sharedID, text: "second", shape: .cloud, color: .purple)
        let other = StarredClipSnapshotItem(id: otherID, text: "other", shape: .moon, color: .blue)

        let initialized = StarredClipsSnapshot(clips: [first, other, conflicting])
        XCTAssertEqual(initialized.clips, [first, other])
        XCTAssertEqual(initialized.clips.map(\.id), initialized.starredOrder.clipIDs)

        let json = """
        {
          "formatVersion": 1,
          "clips": [
            {"id": "\(sharedID.uuidString)", "text": "first", "shape": "circle", "color": "red"},
            {"id": "\(otherID.uuidString)", "text": "other", "shape": "moon", "color": "blue"},
            {"id": "\(sharedID.uuidString)", "text": "second", "shape": "cloud", "color": "purple"}
          ]
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(StarredClipsSnapshot.self, from: json)
        XCTAssertEqual(decoded.clips, [first, other])
        XCTAssertEqual(decoded.clips.map(\.id), decoded.starredOrder.clipIDs)
    }
}
