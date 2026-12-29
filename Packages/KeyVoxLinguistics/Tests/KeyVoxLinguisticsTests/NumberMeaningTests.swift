import XCTest
@testable import KeyVoxLinguistics

final class NumberMeaningTests: XCTestCase {
    private typealias Said = (text: String, role: LexicalRole, lemma: String)

    private let quantity: Said = ("temperature", .noun, "temperature")
    private let happening: Said = ("meeting", .noun, "meeting")
    private let the: Said = ("the", .determiner, "the")
    private let being: Said = ("is", .verb, "be")
    private let at: Said = ("at", .preposition, "at")
    private let number: Said = ("5.30", .number, "5.30")

    func testReadsTheNumberAfterAQuantityAsItsValue() {
        XCTAssertEqual(meaning(of: [the, quantity, being, number]), .value)
        XCTAssertEqual(meaning(of: [the, quantity, being, at, number]), .value)
        XCTAssertEqual(meaning(of: [("set", .verb, "set"), the, quantity, at, number]), .value)
        XCTAssertNil(meaning(of: [the, happening, being, number]))
        XCTAssertNil(meaning(of: [the, happening, being, at, number]))
    }

    func testReadsTheSubjectAndNotAPhraseThatDescribesIt() {
        let of: Said = ("about", .preposition, "about")
        XCTAssertEqual(meaning(of: [the, quantity, of, the, happening, being, number]), .value)
        XCTAssertNil(meaning(of: [the, happening, of, the, quantity, being, number]))
    }

    func testLeavesOpenWhetherAClockTimeFollowsAQuantity() {
        XCTAssertEqual(meaning(of: [("check", .verb, "check"), the, quantity, at, number]), .valueOrTime)
    }

    func testReadsANumberBeforeAUnitAsAValue() {
        XCTAssertEqual(meaning(of: [the, happening, being, number, ("liters", .noun, "liter")]), .value)
    }

    func testDoesNotReadPastTheClause() {
        XCTAssertNil(meaning(of: [the, quantity, being, ("fine", .adjective, "fine"), ("and", .conjunction, "and"), number]))
    }

    private func meaning(of words: [Said]) -> NumberMeaning? {
        var text = ""
        var tokens: [LinguisticToken] = []
        for word in words {
            text += text.isEmpty ? "" : " "
            let range = NSRange(location: text.utf16.count, length: word.text.utf16.count)
            tokens.append(LinguisticToken(range: range, role: word.role, lemma: word.lemma))
            text += word.text
        }
        return NumberMeaning(ofNumberAt: (text as NSString).range(of: number.text), in: text, tokens: tokens)
    }
}
