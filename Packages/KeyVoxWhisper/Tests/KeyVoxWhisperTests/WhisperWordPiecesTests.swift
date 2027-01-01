import KeyVoxSpeechRuntime
import XCTest
@testable import KeyVoxWhisper

final class WhisperWordPiecesTests: XCTestCase {
    private let vocabulary = ["a", "b", "c", "1", "'", "s", " ", "-", "bc", "ab", " a", "abc", "'s", " 1", "c1"]
    private lazy var pieces = WhisperWordPieces(pieces: vocabulary.enumerated().map { (whisper_token($0), $1) })

    func testLettersJoinInTheOrderOfTheVocabulary() {
        // The longest piece at the start would be another one.
        XCTAssertEqual(written("abc"), ["abc"])
        XCTAssertEqual(written("abcc"), ["abc", "c"])
        XCTAssertEqual(written("abb"), ["ab", "b"])
        XCTAssertEqual(written(" abc"), [" a", "bc"])
    }

    func testPiecesEndWhereWordsNumbersAndContractionsDo() {
        XCTAssertEqual(written("c1"), ["c", "1"])
        XCTAssertEqual(written("ab's 1-a"), ["ab", "'s", " 1", "-", "a"])
    }

    func testTextTheVocabularyCannotWriteHasNoPieces() {
        XCTAssertNil(written("ax"))
        XCTAssertNil(written("é"))
    }

    private func written(_ text: String) -> [String]? {
        pieces.pieces(of: text)?.map { vocabulary[Int($0)] }
    }
}
