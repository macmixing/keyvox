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
            starredOrder: order,
            scratchText: ""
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
        let scratchText = "  scratch\n\tpage  \r\n"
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
        let snapshot = StarredClipsSnapshot(clips: [first, second], scratchText: scratchText)

        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(StarredClipsSnapshot.self, from: data)

        XCTAssertEqual(decoded, snapshot)
        XCTAssertEqual(decoded.scratchText, scratchText)
        XCTAssertEqual(decoded.formatVersion, 1)
        XCTAssertEqual(decoded.clips.map(\.id), [first.id, second.id])
        XCTAssertEqual(decoded.clips[0].text, "  Hello\nWorld  ")
        XCTAssertEqual(decoded.clips[1].text, "🎉\r\n  trailing\t")
    }

    func testUnavailableShapeKeepsBothClipsAndScratchInOrder() throws {
        let first = StarredClipSnapshotItem(id: UUID(), text: UUID().uuidString, shape: .circle, color: .red)
        let second = StarredClipSnapshotItem(id: UUID(), text: UUID().uuidString, shape: .bolt, color: .mint)
        let expected = StarredClipsSnapshot(clips: [first, second], scratchText: UUID().uuidString, scratchIndex: 1)
        let data = try JSONEncoder().encode(expected)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var clips = try XCTUnwrap(json["clips"] as? [[String: Any]])

        let unavailable: [Any?] = [UUID().uuidString, nil, NSNull(), 42]
        for value in unavailable {
            clips[0]["shape"] = value
            json["clips"] = clips
            let encoded = try JSONSerialization.data(withJSONObject: json)
            XCTAssertEqual(try JSONDecoder().decode(StarredClipsSnapshot.self, from: encoded), expected)
        }

        clips[0].removeValue(forKey: "text")
        json["clips"] = clips
        let missingText = try JSONSerialization.data(withJSONObject: json)
        XCTAssertThrowsError(try JSONDecoder().decode(StarredClipsSnapshot.self, from: missingText))
    }

    func testSnapshotJSONContainsOnlyVersionScratchTextAndMinimalClipFields() throws {
        let timestamp = Date(timeIntervalSince1970: 1_765_123_456)
        let clip = Clip(
            text: "exact text\nline 2",
            shape: .crown,
            color: .mint,
            createdAt: timestamp,
            modifiedAt: timestamp.addingTimeInterval(120)
        )
        let snapshot = StarredClipsSnapshot(
            clips: [clip],
            starredOrder: StarredClipOrder(clipIDs: [clip.id]),
            scratchText: "scratch page"
        )

        let data = try JSONEncoder().encode(snapshot)
        let rawObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(Set(rawObject.keys), ["formatVersion", "clips", "scratchText"])
        XCTAssertEqual(rawObject["formatVersion"] as? Int, 1)
        XCTAssertEqual(rawObject["scratchText"] as? String, "scratch page")

        let rawClips = try XCTUnwrap(rawObject["clips"] as? [[String: Any]])
        XCTAssertEqual(rawClips.count, 1)
        XCTAssertEqual(Set(rawClips[0].keys), ["id", "text", "shape", "color"])
        XCTAssertEqual(rawClips[0]["id"] as? String, clip.id.uuidString)
        XCTAssertEqual(rawClips[0]["text"] as? String, "exact text\nline 2")
        XCTAssertEqual(rawClips[0]["shape"] as? String, "crown")
        XCTAssertEqual(rawClips[0]["color"] as? String, "mint")
    }

    func testArrangingReordersClipsKeepingScratchTextAndVersion() {
        let a = StarredClipSnapshotItem(id: UUID(), text: "a", shape: .circle, color: .red)
        let b = StarredClipSnapshotItem(id: UUID(), text: "b", shape: .square, color: .blue)
        let c = StarredClipSnapshotItem(id: UUID(), text: "c", shape: .moon, color: .mint)
        let snapshot = StarredClipsSnapshot(clips: [a, b, c], scratchText: "scratch")

        let arranged = snapshot.arranged(as: [c.id, UUID(), a.id])

        XCTAssertEqual(arranged.clips, [c, a, b])
        XCTAssertEqual(arranged.scratchText, "scratch")
        XCTAssertEqual(arranged.formatVersion, snapshot.formatVersion)
    }

    func testSnapshotDeduplicatesClipIDsOnInitAndDecodePreservingFirstOccurrence() throws {
        let sharedID = UUID()
        let otherID = UUID()
        let first = StarredClipSnapshotItem(id: sharedID, text: "first", shape: .circle, color: .red)
        let conflicting = StarredClipSnapshotItem(id: sharedID, text: "second", shape: .cloud, color: .purple)
        let other = StarredClipSnapshotItem(id: otherID, text: "other", shape: .moon, color: .blue)

        let initialized = StarredClipsSnapshot(clips: [first, other, conflicting], scratchText: "")
        XCTAssertEqual(initialized.clips, [first, other])
        XCTAssertEqual(initialized.clips.map(\.id), initialized.starredOrder.clipIDs)

        let json = """
        {
          "formatVersion": 1,
          "scratchText": "",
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
