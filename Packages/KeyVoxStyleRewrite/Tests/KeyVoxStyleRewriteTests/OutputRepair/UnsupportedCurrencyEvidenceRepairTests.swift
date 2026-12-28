import XCTest
@testable import KeyVoxStyleRewrite

final class UnsupportedCurrencyEvidenceRepairTests: LinguisticAnalyzerTestCase {
    private func assertRepairs(
        _ cases: [(original: String, rewritten: String, expected: String)],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for testCase in cases {
            XCTAssertEqual(
                OutputRepair.repairModelOutput(original: testCase.original, rewritten: testCase.rewritten),
                testCase.expected,
                testCase.original,
                file: file,
                line: line
            )
        }
    }

    func testNumberWithNothingAboutMoneyNearItLosesItsCurrency() {
        assertRepairs([
            ("There's about 90.", "There's about $90.", "There's about 90."),
            ("I think it's 450 now.", "I think it's $450 now.", "I think it's 450 now."),
            ("She ran forty and I ran sixty.", "She ran $40 and I ran $60.", "She ran 40 and I ran 60."),
        ])
    }

    func testNumberThatCountsLosesItsCurrencyBesideWordsAboutMoney() {
        assertRepairs([
            ("I paid for 12 tickets.", "I paid for $12 tickets.", "I paid for 12 tickets."),
            ("We spent 45 minutes on the budget.", "We spent $45 minutes on the budget.", "We spent 45 minutes on the budget."),
            ("The refund covers 3 broken lamps.", "The refund covers $3 broken lamps.", "The refund covers 3 broken lamps."),
            ("The fee is listed on page 12.", "The fee is listed on page $12.", "The fee is listed on page 12."),
            ("Pay the bill by 5 PM.", "Pay the bill by $5 PM.", "Pay the bill by 5 PM."),
            ("Rent is due on the 3rd.", "Rent is due on the $3rd.", "Rent is due on the 3rd."),
        ])
    }

    func testPriceSaidWithoutItsCurrencyKeepsTheCurrency() {
        assertRepairs([
            ("The deposit was 450.", "The deposit was $450.", "The deposit was $450."),
            ("I paid 90 for that.", "I paid $90 for that.", "I paid $90 for that."),
            ("Lunch was twelve dollars and dinner was 40.", "Lunch was $12 and dinner was $40.", "Lunch was $12 and dinner was $40."),
            ("The rent went up. It's 900 now.", "The rent went up. It's $900 now.", "The rent went up. It's $900 now."),
        ])
    }

    func testPriceThatKeepsItsCurrencyHasTheDictatedAmount() {
        assertRepairs([
            ("The deposit was one hundred fifty.", "The deposit was $15.", "The deposit was $150."),
            ("The low bid came in at 140,000.", "The low bid came in at $19.", "The low bid came in at $140,000."),
            (
                "I paid five hundred and two hundred fifty more for shipping.",
                "I paid $525 more for shipping.",
                "I paid $500 and $250 more for shipping."
            ),
        ])
    }

    func testAmountWhoseThousandWasSaidWithAnotherNumberStaysAsSaid() {
        assertRepairs([
            (
                "The price is somewhere between three and 4,000 dollars.",
                "The price is somewhere between $3 and $4,000.",
                "The price is somewhere between three and $4,000."
            ),
        ])
    }

    func testAddedCurrencyWordIsRemovedButWeightsStay() {
        assertRepairs([
            ("He ran about sixty.", "He ran about sixty dollars.", "He ran about 60."),
            ("The dog weighs about six pounds.", "The dog weighs about six pounds.", "The dog weighs about six pounds."),
        ])
    }

    func testCentsSaidAfterTheUnitBelongToThePrice() {
        assertRepairs([
            ("It was three dollars nineteen.", "It was $3.19.", "It was $3.19."),
            (
                "It used to be a dollar ninety nine, now it's like four fifty.",
                "It used to be $99, now it's like $45.",
                "It used to be $1.99, now it's like $4.50."
            ),
        ])
    }

    func testRepeatedCentsWithoutAnAmountDoNotStopTheRepair() {
        let text = "Seven dollars and cents stopped seven cents, then five, one, two and cents."

        XCTAssertFalse(SpokenNumber.all(in: text).isEmpty)
    }
}
