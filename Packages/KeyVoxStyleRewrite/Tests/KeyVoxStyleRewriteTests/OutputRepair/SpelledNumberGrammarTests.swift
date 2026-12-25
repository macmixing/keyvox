import Foundation
import XCTest
@testable import KeyVoxStyleRewrite

final class SpelledNumberGrammarTests: XCTestCase {
    private let formatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .spellOut
        return formatter
    }()

    func testEveryPhraseTheFormatterReadsStaysReadable() throws {
        let numberWords = try [0, 1, 5, 19, 20, 90].map(spelled)
        let scaleWords = try [100, 1_000, 1_000_000].map { try XCTUnwrap(spelled($0).split(separator: " ").last) }
        let otherWords = ["and", "minus", "point", "infinite", "zeroth", "hundredth", "oh", "first", "or", "5"]
        let words = numberWords + scaleWords.map(String.init) + otherWords
        let longPhrases = pairs(of: pairs(of: ["one", "hundred", "point", "infinite", "zeroth"]))

        var readablePhraseCount = 0
        for phrase in phrases(of: words) + longPhrases {
            let expected = formatterValue(of: phrase)
            readablePhraseCount += expected == nil ? 0 : 1
            XCTAssertEqual(RepairNumberParsing.parsedSpellOutNumberPhrase(phrase), expected, phrase)
        }
        XCTAssertGreaterThan(readablePhraseCount, words.count)
    }

    func testSpelledValuesOfEveryMagnitudeStayReadable() throws {
        // The formatter does not read back its own spellings of larger values.
        for exponent in 0..<15 {
            let magnitude = (0..<exponent).reduce(1) { value, _ in value * 10 }
            for value in [magnitude, magnitude * 7 + 3, magnitude * 9 + 45, -magnitude] {
                XCTAssertEqual(RepairNumberParsing.parsedSpellOutNumberPhrase(try spelled(value)), value)
                XCTAssertEqual(RepairNumberParsing.parsedSpellOutInteger(try spelled(value)), value)
            }
        }
    }

    func testPhraseEndStopsAtTheFirstWordTheNumberCannotHold() {
        XCTAssertEqual(phraseEnd(in: "five or six people went home"), 1)
        XCTAssertEqual(phraseEnd(in: "one two three four"), 1)
        XCTAssertEqual(phraseEnd(in: "one hundred two hundred"), 3)
        XCTAssertEqual(phraseEnd(in: "one hundred and we left"), 2)
        XCTAssertEqual(phraseEnd(in: "twenty five people"), 2)
        XCTAssertEqual(phraseEnd(in: "people and twenty five"), 0)
    }

    func testPhraseValuesReadEachNumberOnceAndStopAtTheLimit() {
        let tokens = RepairTokenization.wordTokens(in: "one or two days and then twenty five people")

        XCTAssertEqual(RepairNumberParsing.spellOutNumberPhraseValues(in: tokens), [1, 2, 25])
        XCTAssertEqual(RepairNumberParsing.spellOutNumberPhraseValues(in: tokens, limit: 2), [1, 2])
    }

    private func phraseEnd(in text: String) -> Int {
        SpelledNumberGrammar.phraseEnd(startingAt: 0, in: RepairTokenization.wordTokens(in: text))
    }

    private func spelled(_ value: Int) throws -> String {
        try XCTUnwrap(formatter.string(from: NSNumber(value: value)))
    }

    private func phrases(of words: [String]) -> [String] {
        let pairs = pairs(of: words)
        let triples = pairs.enumerated().flatMap { index, pair in
            stride(from: index % 5, to: words.count, by: 5).map { "\(pair) \(words[$0])" }
        }
        return words + pairs + triples
    }

    private func pairs(of words: [String]) -> [String] {
        words.flatMap { first in words.map { "\(first) \($0)" } }
    }

    /// The value the formatter reads when its own spelling of that value appears, in order, in the phrase.
    private func formatterValue(of phrase: String) -> Int? {
        for form in [phrase, phrase.replacingOccurrences(of: " ", with: "-")] {
            guard let number = formatter.number(from: form),
                  let value = Int(exactly: number.doubleValue),
                  let spelling = formatter.string(from: NSNumber(value: value)) else {
                continue
            }
            var remaining = words(in: spelling)[...]
            let leavesNumberUnmatched = words(in: form).contains { word in
                if word == remaining.first {
                    remaining = remaining.dropFirst()
                    return false
                }
                return isWholeNumber(word)
            }
            if remaining.isEmpty, !leavesNumberUnmatched {
                return value
            }
        }
        return nil
    }

    private func isWholeNumber(_ word: String) -> Bool {
        formatter.number(from: word).flatMap { formatter.string(from: $0) } == word
    }

    private func words(in text: String) -> [String] {
        text.split { $0.isWhitespace || $0 == "-" }.map(String.init)
    }
}
