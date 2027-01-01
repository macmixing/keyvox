import XCTest
@testable import KeyVoxPronunciation

final class HashedWordListTests: XCTestCase {
    func testLookupKnowsHashedWordsWithoutReplacingStoredPronunciations() throws {
        // As `Tools/Pronunciation/filter_words.py` writes "lantern" and "window".
        let hashes = "a08bf79c66c3594f\n71f304ea62c01cbd\n"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try hashes.write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }

        let lookup = PronunciationLookup(pronunciationsByWord: ["window": "W-IH-N-D-OW"])
            .adding(try HashedWordList(contentsOf: url))

        XCTAssertEqual(lookup.pronunciation(for: "lantern"), PhoneticEncoder().fallbackSignature(for: "lantern"))
        XCTAssertEqual(lookup.pronunciation(for: "window"), "W-IH-N-D-OW")
        XCTAssertNil(lookup.pronunciation(for: "lanterns"))
    }

    func testEveryBundledHashIsReadable() throws {
        let url = try XCTUnwrap(KeyVoxPronunciationResources.url(named: "hashed-words-v1", extension: "txt"))
        let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
        XCTAssertFalse(lines.isEmpty)
        XCTAssertTrue(lines.allSatisfy { UInt64($0, radix: 16) != nil })
    }
}
