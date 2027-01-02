import XCTest
@testable import KeyVoxPronunciation

final class HashedWordListTests: XCTestCase {
    func testLookupOpensHashedWordsWithoutReplacingStoredPronunciations() throws {
        // As `Tools/Pronunciation/filter_words.py` writes "lantern" and "window".
        let rows = "a08bf79c66c3594f\t8eef8387ef8c\n71f304ea62c01cbd\t12\n"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try rows.write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }

        let hashedWords = try HashedWordList(contentsOf: url)
        let lookup = PronunciationLookup(pronunciationsByWord: ["window": "W-IH-N-D-OW"]).adding(hashedWords)

        XCTAssertEqual(lookup.pronunciation(for: "lantern"), "L-AE-N")
        XCTAssertEqual(lookup.pronunciation(for: "window"), "W-IH-N-D-OW")
        XCTAssertNil(lookup.pronunciation(for: "lanterns"))

        let lexicon = PronunciationLexicon(pronunciationLookup: lookup, commonWords: [], hashedWords: hashedWords)
        XCTAssertTrue(lexicon.isWellKnownWord("lantern"))
        XCTAssertFalse(lexicon.isWellKnownWord("lanterns"))
    }

    func testSharedLexiconOpensTheBundledWords() {
        // A word the exclusions take out, though it also names a religious symbol.
        XCTAssertEqual(PronunciationLexicon.shared.pronunciation(for: "swastika"), "S-W-AA-S-T-IH-K-AH")
    }
}
