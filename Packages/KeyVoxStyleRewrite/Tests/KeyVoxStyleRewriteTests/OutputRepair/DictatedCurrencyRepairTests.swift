import XCTest
@testable import KeyVoxStyleRewrite

final class DictatedCurrencyRepairTests: LinguisticAnalyzerTestCase {
    private func assertRepair(_ original: String, _ rewritten: String, _ expected: String, line: UInt = #line) {
        XCTAssertEqual(OutputRepair.repairModelOutput(original: original, rewritten: rewritten), expected, line: line)
    }

    func testDictatedCurrencyReplacesTheOneOfTheRewrite() {
        assertRepair("Send 200 euros to Marc.", "Send $200 to Marc.", "Send €200 to Marc.")
        assertRepair("Send 200 EUR to Marc.", "Send $200 to Marc.", "Send €200 to Marc.")
        assertRepair("Send EUR 200 to Marc.", "Send $200 to Marc.", "Send €200 to Marc.")
        assertRepair("Send 200 USD to Marc.", "Send CA$200 to Marc.", "Send $200 to Marc.")
        assertRepair("It cost 3 million euros.", "It cost $3 million.", "It cost €3 million.")
        assertRepair("Send 200 EUR to Marc.", "Send 200 dollars to Marc.", "Send 200 EUR to Marc.")
    }

    func testCurrencyWithoutASignStaysACode() {
        assertRepair("Send 200 CHF to Marc.", "Send $200 to Marc.", "Send 200 CHF to Marc.")
    }

    func testCurrencySaidOnceIsMeantForTheAmountsAroundIt() {
        assertRepair("It's between 20 and 30 euros.", "It's between $20 and $30.", "It's between €20 and €30.")
        assertRepair(
            "The rent is 900 euros and the deposit is 200 dollars.",
            "The rent is $900 and the deposit is $200.",
            "The rent is €900 and the deposit is $200."
        )
    }

    func testCurrencyThatFitsOrIsNotClearStays() {
        assertRepair("Send 200 CAD to Marc.", "Send $200 to Marc.", "Send $200 to Marc.")
        assertRepair("It cost 20 pounds.", "It cost $20.", "It cost $20.")
        assertRepair("It's 80 cents.", "It's €0.80.", "It's €0.80.")
    }
}
