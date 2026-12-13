import Foundation
import XCTest
@testable import KeyVoxClips

final class ClipModelTests: XCTestCase {
    func testClipShapeCasesRawValuesAndSymbols() throws {
        let expected: [(ClipShape, String, String)] = [
            (.circle, "circle", "circle.fill"),
            (.square, "square", "square.fill"),
            (.triangle, "triangle", "triangle.fill"),
            (.diamond, "diamond", "diamond.fill"),
            (.hexagon, "hexagon", "hexagon.fill"),
            (.heart, "heart", "heart.fill"),
            (.moon, "moon", "moon.fill"),
            (.bolt, "bolt", "bolt.fill"),
            (.drop, "drop", "drop.fill"),
            (.leaf, "leaf", "leaf.fill"),
            (.flame, "flame", "flame.fill"),
            (.cloud, "cloud", "cloud.fill"),
        ]

        XCTAssertEqual(ClipShape.allCases.count, 12)
        XCTAssertEqual(ClipShape.allCases, expected.map(\.0))

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        for (shape, expectedRawValue, expectedSymbol) in expected {
            XCTAssertEqual(shape.rawValue, expectedRawValue)
            XCTAssertEqual(shape.symbolName, expectedSymbol)
            XCTAssertEqual(ClipShape(rawValue: expectedRawValue), shape)

            let data = try encoder.encode(shape)
            XCTAssertEqual(String(data: data, encoding: .utf8), "\"\(expectedRawValue)\"")
            XCTAssertEqual(try decoder.decode(ClipShape.self, from: data), shape)
        }
    }

    func testClipColorCasesAndRawValues() throws {
        let expected: [(ClipColor, String)] = [
            (.red, "red"),
            (.orange, "orange"),
            (.brown, "brown"),
            (.green, "green"),
            (.mint, "mint"),
            (.cyan, "cyan"),
            (.blue, "blue"),
            (.purple, "purple"),
        ]

        XCTAssertEqual(ClipColor.allCases.count, 8)
        XCTAssertEqual(ClipColor.allCases, expected.map(\.0))

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        for (color, expectedRawValue) in expected {
            XCTAssertEqual(color.rawValue, expectedRawValue)
            XCTAssertEqual(ClipColor(rawValue: expectedRawValue), color)

            let data = try encoder.encode(color)
            XCTAssertEqual(String(data: data, encoding: .utf8), "\"\(expectedRawValue)\"")
            XCTAssertEqual(try decoder.decode(ClipColor.self, from: data), color)
        }
    }

    func testClipPreservesExactTextContent() throws {
        let samples = [
            "  leading and trailing spaces   ",
            "line 1\nline 2\n\nline 4",
            "\r\nwindows\r\nbreaks\r\n",
            "\t\tindented\t ",
            "",
            "🚀👩‍💻🏽🇺🇸✨\n  keep emoji & whitespace  ",
        ]

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let timestamp = Date(timeIntervalSince1970: 1_765_100_000)

        for sample in samples {
            let clip = Clip(
                id: UUID(),
                text: sample,
                shape: .sparkleFreeDefault,
                color: .blue,
                createdAt: timestamp,
                modifiedAt: timestamp
            )
            XCTAssertEqual(clip.text, sample)

            let data = try encoder.encode(clip)
            let decoded = try decoder.decode(Clip.self, from: data)
            XCTAssertEqual(decoded, clip)
            XCTAssertEqual(decoded.text, sample)
        }
    }

    func testClipIdentityTimestampsAndDuplicateLooksAllowed() {
        let id1 = UUID()
        let id2 = UUID()
        let created = Date(timeIntervalSince1970: 1_765_000_000)
        let modified = Date(timeIntervalSince1970: 1_765_000_500)

        var first = Clip(
            id: id1,
            text: "alpha",
            shape: .heart,
            color: .red,
            createdAt: created
        )
        XCTAssertEqual(first.id, id1)
        XCTAssertEqual(first.createdAt, created)
        XCTAssertEqual(first.modifiedAt, created)

        first.text = "  beta\ngamma  "
        first.shape = .flame
        first.color = .orange
        first.modifiedAt = modified

        XCTAssertEqual(first.id, id1)
        XCTAssertEqual(first.text, "  beta\ngamma  ")
        XCTAssertEqual(first.createdAt, created)
        XCTAssertEqual(first.modifiedAt, modified)

        let duplicateLook = Clip(
            id: id2,
            text: "other",
            shape: .flame,
            color: .orange,
            createdAt: created,
            modifiedAt: modified
        )
        XCTAssertNotEqual(first.id, duplicateLook.id)
        XCTAssertEqual(first.shape, duplicateLook.shape)
        XCTAssertEqual(first.color, duplicateLook.color)
    }
}

private extension ClipShape {
    static var sparkleFreeDefault: ClipShape { .hexagon }
}
