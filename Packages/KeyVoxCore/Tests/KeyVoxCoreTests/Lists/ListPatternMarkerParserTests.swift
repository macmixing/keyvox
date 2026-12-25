import Foundation
import XCTest
@testable import KeyVoxCore

final class ListPatternMarkerParserTests: XCTestCase {
    func testLongestSpelledIntegersStayWithinTheLimitInEveryLocale() {
        for identifier in Locale.availableIdentifiers {
            let formatter = spellOutFormatter(localeIdentifier: identifier)
            for digit in 1...9 {
                let longestOfDigit = (0..<18).reduce(0) { value, _ in value * 10 + digit }
                for value in [longestOfDigit, -longestOfDigit] {
                    guard let spelled = formatter.string(from: NSNumber(value: value)) else { continue }
                    assertCanSpellInteger(spelled.decomposedStringWithCanonicalMapping, identifier)
                }
            }
            for value in [Int.max, Int.min] {
                guard let spelled = formatter.string(from: NSNumber(value: value)) else { continue }
                assertCanSpellInteger(spelled.decomposedStringWithCanonicalMapping, identifier)
            }
        }
    }

    func testSpacingDoesNotCountTowardTheSpelledIntegerLimit() throws {
        let limit = ListPatternMarkerParser.maximumSpelledIntegerLength
        let spelled = try XCTUnwrap(spellOutFormatter(localeIdentifier: "en").string(from: 21))
        let stretched = spelled.replacingOccurrences(of: "-", with: String(repeating: " ", count: limit))

        let markers = ListPatternMarkerParser().markers(in: stretched + " x", languageCode: "en")

        XCTAssertGreaterThan((stretched as NSString).length, limit)
        XCTAssertTrue(markers.isEmpty)
    }

    func testTextLongerThanAnySpelledIntegerIsNotCheckedAsOne() {
        let limit = ListPatternMarkerParser.maximumSpelledIntegerLength

        XCTAssertTrue(canSpellInteger(String(repeating: "a", count: limit)))
        XCTAssertFalse(canSpellInteger(String(repeating: "a", count: limit + 1)))
    }

    func testKeepsMarkersThatAreFurtherApartThanAnySpelledInteger() {
        let filler = String(repeating: "word ", count: ListPatternMarkerParser.maximumSpelledIntegerLength)
        let text = "1. \(filler)2. \(filler)3. \(filler)"

        let markers = ListPatternMarkerParser().markers(in: text, languageCode: "en")

        XCTAssertEqual(markers.map(\.number), [1, 2, 3])
    }

    func testRecoversMarkerAttachedToDomainBeforeMoreText() throws {
        let spelled = try XCTUnwrap(spellOutFormatter(localeIdentifier: "en").string(from: 3))
        let markers = ListPatternMarkerParser().markers(in: spelled + "example.com and more", languageCode: "en")

        XCTAssertEqual(markers.map(\.number), [3])
        XCTAssertEqual(markers.map(\.contentStart), [(spelled as NSString).length])
    }

    private func spellOutFormatter(localeIdentifier: String) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .spellOut
        formatter.locale = Locale(identifier: localeIdentifier)
        return formatter
    }

    private func canSpellInteger(_ text: String) -> Bool {
        let nsText = text as NSString
        return ListPatternMarkerParser.canSpellInteger(
            in: NSRange(location: 0, length: nsText.length),
            of: nsText
        )
    }

    private func assertCanSpellInteger(_ spelled: String, _ localeIdentifier: String) {
        XCTAssertTrue(canSpellInteger(spelled), localeIdentifier)
    }
}
