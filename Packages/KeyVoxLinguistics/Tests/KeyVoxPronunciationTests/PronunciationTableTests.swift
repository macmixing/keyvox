import Foundation
import XCTest
@testable import KeyVoxPronunciation

final class PronunciationTableTests: XCTestCase {
    private var fileURL: URL!

    override func setUp() {
        fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).tsv")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    func testBundledLexiconIsReadAsATableWithEveryLine() throws {
        let url = try XCTUnwrap(KeyVoxPronunciationResources.url(named: "lexicon-v1", extension: "tsv"))
        let table = try XCTUnwrap(PronunciationTable(contentsOf: url))
        for line in try String(contentsOf: url, encoding: .utf8).split(separator: "\n") {
            let fields = line.split(separator: "\t").map(String.init)
            guard table.pronunciation(for: fields[0]) == fields[1] else {
                return XCTFail("A bundled line is missing from the table")
            }
        }
    }

    func testRepeatedWordKeepsItsLastPronunciation() throws {
        let table = try XCTUnwrap(table("ab\tA\n\ncd\tC\nab\tB"))
        XCTAssertEqual(table.pronunciation(for: "ab"), "B")
        XCTAssertEqual(table.pronunciation(for: "cd"), "C")
    }

    func testOnlyWholeWordsMatch() throws {
        let table = try XCTUnwrap(table("ab\tA\ncd\tC\n"))
        for key in ["", "a", "abc", "AB", "ab\t", "ab\tA", "ab\tA\ncd", "a\u{301}b"] {
            XCTAssertNil(table.pronunciation(for: key))
        }
    }

    func testLinesThatNeedParsingKeepTheirPronunciations() throws {
        for text in ["ab\tA\r\ncd\tC\r\n", "# note\nab\tA\ncd\tC\n", "Áb\tA\n cd \tC \n"] {
            XCTAssertNil(try table(text))
            let lookup = PronunciationLexicon.loadPronunciations(from: fileURL)
            XCTAssertEqual(lookup.pronunciation(for: "ab"), "A")
            XCTAssertEqual(lookup.pronunciation(for: "cd"), "C")
        }
    }

    func testIncompleteOrMissingFilesAreNotTables() throws {
        for text in ["ab\tA\ncd", "ab\tA\ncd\t", "ab\tA\n\tC\n"] {
            XCTAssertNil(try table(text))
        }
        try FileManager.default.removeItem(at: fileURL)
        XCTAssertNil(PronunciationTable(contentsOf: fileURL))
        XCTAssertNil(PronunciationLexicon.loadPronunciations(from: fileURL).pronunciation(for: "ab"))
    }

    private func table(_ text: String) throws -> PronunciationTable? {
        try Data(text.utf8).write(to: fileURL)
        return PronunciationTable(contentsOf: fileURL)
    }
}
