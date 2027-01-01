import XCTest
@testable import KeyVoxParakeet

final class ParakeetWordPiecesTests: XCTestCase {
    private let vocabulary = ["a", "b", "c", " ", "bc", "ab", " a", "abc", "é"]
    private lazy var pieces = ParakeetWordPieces(pieces: vocabulary.enumerated().map { (Int32($0), $1) })

    func testLettersJoinInTheOrderOfTheVocabulary() {
        // The longest piece at the start would be another one.
        XCTAssertEqual(written("abc"), ["abc"])
        XCTAssertEqual(written("abb"), ["ab", "b"])
        XCTAssertEqual(written(" abc"), [" a", "bc"])
        XCTAssertEqual(written("éab"), ["é", "ab"])
    }

    func testTextTheVocabularyCannotWriteHasNoPieces() {
        XCTAssertNil(written("ax"))
        XCTAssertNil(written(""))
    }

    private func written(_ text: String) -> [String]? {
        pieces.pieces(of: text)?.map { vocabulary[Int($0)] }
    }
}
