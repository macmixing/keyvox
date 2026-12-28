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

    func testSmallerUnitBelongsToTheAmountBeforeIt() {
        assertRepair("I paid 5 USD and 50 cents for it.", "I paid $5.50 for it.", "I paid $5.50 for it.")
        assertRepair("I paid 5 GBP and 50 pence for it.", "I paid £5.50 for it.", "I paid £5.50 for it.")
        assertRepair("It's 80 euro cents.", "It's €0.80.", "It's €0.80.")
        assertRepair("It's 80 euro cents.", "It's $0.80.", "It's €0.80.")
        assertRepair("Stamps are 80 euro cents each.", "Stamps are 80 euro cents each.", "Stamps are 80 euro cents each.")
    }

    func testAmountWithItsOwnCurrencyDoesNotTakeTheOneOfAnother() {
        assertRepair("I paid 20 pounds and she paid 25 euros.", "I paid $20 and she paid $25.", "I paid $20 and she paid €25.")
        assertRepair("It's 20 Canadian dollars and 15 euros.", "It's $20 and $15.", "It's $20 and €15.")
        assertRepair("It's 20 Swiss francs and 25 euros.", "It's $20 and $25.", "It's 20 Swiss francs and €25.")
    }

    func testCurrencyOfARangeIsMeantForBothOfItsAmounts() {
        assertRepair("It's 20 to 30 euros.", "It's $20-30.", "It's €20-30.")
        assertRepair("It's two or three hundred euros.", "It's $200 or $300.", "It's €200 or €300.")
    }

    func testCodeStaysOnTheSideOfTheAmountItWasSaidOn() {
        assertRepair("Please wire CHF 1500 to Anna.", "Please wire $1,500 to Anna.", "Please wire CHF 1,500 to Anna.")
        assertRepair("Please wire CHF 1500 to Anna.", "Please wire CHF $1,500 to Anna.", "Please wire CHF 1,500 to Anna.")
    }

    func testAmountOnTheOtherSideOfItsCodeIsNotWrittenTwice() {
        assertRepair("The total is 90 USD.", "The total is USD 90.", "The total is USD 90.")
        assertRepair("The total is 90 euros.", "The total is USD 90.", "The total is €90.")
        assertRepair("I paid 12 USD and 50 cents to Tom.", "I paid USD 12.50 to Tom.", "I paid USD 12.50 to Tom.")
    }
}
