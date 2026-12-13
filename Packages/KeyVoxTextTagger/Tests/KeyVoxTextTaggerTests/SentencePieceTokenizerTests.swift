import Foundation
import XCTest
@testable import KeyVoxTextTagger

final class SentencePieceTokenizerTests: XCTestCase {
    private var tableURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // KeyVoxTextTaggerTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // KeyVoxTextTagger
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent()
            .appendingPathComponent("Tools/Models/text-tagger/tokenizer.bin")
    }

    // Reference IDs from SentencePiece 0.2.1 and the English training model.
    func testWhitespaceAndPunctuationStayInContextOutsideWordRanges() throws {
        let tokenizer = try SentencePieceTokenizer(url: tableURL)
        let text = "Aa.  B\n\nC\td\r\u{A0}EF "
        let words = [0..<2, 5..<6, 8..<9, 10..<11, 13..<15].map { NSRange($0) }
        let output = tokenizer.encode(text, words: words)
        XCTAssertEqual(output.ids, [356, 480, 257, 390, 758, 11, 11, 854, 10, 320, 14, 195, 161, 18291, 390])
        XCTAssertEqual(output.ranges, [0..<2, 4..<5, 7..<8, 9..<10, 13..<14])

        let candidate = tokenizer.encode(text, words: [])
        XCTAssertEqual(candidate.ids, output.ids)
        XCTAssertTrue(candidate.ranges.isEmpty)
    }

    func testUTF16SpansIncludeEveryFallbackByteAndPreserveCombiningMarks() throws {
        let tokenizer = try SentencePieceTokenizer(url: tableURL)
        let text = "Æx💚\u{10400}b\u{301} \u{10FFFD}X"
        let words = [0..<2, 4..<8, 11..<12].map { NSRange($0) }
        let output = tokenizer.encode(text, words: words)
        XCTAssertEqual(output.ids, [
            390, 29827, 1359, 32572, 241, 145, 145, 129, 1055, 29939, 390, 245, 144, 192, 190, 2458
        ])
        XCTAssertEqual(output.ranges, [1..<3, 4..<10, 15..<16])
    }

    func testUnigramScoresCanFavorMultiplePiecesOverAWholeWord() throws {
        let tokenizer = try SentencePieceTokenizer(url: tableURL)
        // The vocabulary also contains the entire input as piece 3492.
        let output = tokenizer.encode("Its", words: [NSRange(location: 0, length: 3)])
        XCTAssertEqual(output.ids, [301, 264])
        XCTAssertEqual(output.ranges, [0..<2])
    }

    func testDummyPrefixIsAddedOnlyForNonemptyInput() throws {
        let tokenizer = try SentencePieceTokenizer(url: tableURL)
        XCTAssertTrue(tokenizer.encode("", words: []).ids.isEmpty)
        XCTAssertEqual(tokenizer.encode("  ", words: []).ids, [390, 390, 390])
        XCTAssertEqual(tokenizer.encode("\r\n", words: []).ids, [390, 14, 11])
    }

    func testTruncatedTableIsRejected() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(contentsOf: tableURL).dropLast().write(to: url)
        XCTAssertThrowsError(try SentencePieceTokenizer(url: url))
    }
}
