import Foundation
import XCTest
@testable import KeyVoxPronunciation

final class LetterSoundRulesTests: XCTestCase {
    private let rules = LetterSoundRules(text: Data("a\tAE\nb\tB\ne\t\nx\tK-S\nabe\tEY\n".utf8))

    func testWidestRuleThatFitsApplies() {
        XCTAssertEqual(rules.phonemes(for: "ab"), [.ae, .b])
        XCTAssertEqual(rules.phonemes(for: "bax"), [.b, .ae, .k, .s])
        XCTAssertEqual(rules.phonemes(for: "abe"), [.ae, .ey])
        XCTAssertEqual(rules.phonemes(for: "abe", widestSpan: 2), [.ae, .b])
        XCTAssertEqual(rules.phonemes(for: "abe", widestSpan: LetterSoundRules.widestSpan + 2), [.ae, .ey])
    }

    func testEveryBundledRuleIsReadableAndEveryLetterHasOne() throws {
        let url = try XCTUnwrap(KeyVoxPronunciationResources.url(named: "letter-sounds-v1", extension: "tsv"))
        var letters = ""
        for line in try String(contentsOf: url, encoding: .utf8).split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            XCTAssertEqual(fields.count, 2)
            XCTAssertLessThanOrEqual(fields[0].count, LetterSoundRules.widestSpan)
            for symbol in fields[1].split(separator: PronunciationLexicon.phonemeSeparator) {
                XCTAssertNotNil(Phoneme(symbol: symbol))
            }
            if fields[0].count == 1 { letters += fields[0] }
        }
        XCTAssertEqual(letters, "abcdefghijklmnopqrstuvwxyz")
    }
}
