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

    func testAmountSaidWithMoreWordsThanItsNumberKeepsAllOfThem() {
        assertRepairs([
            ("We raised half a million.", "We raised $500,000.", "We raised half a million."),
            ("There were a couple hundred people.", "There were $200 people.", "There were a couple hundred people."),
            ("It's two and a half.", "It's $2.50.", "It's two and a half."),
            ("It's a million and a half.", "It's $1.5 million.", "It's a million and a half."),
            ("It cost half a million.", "It cost $500,000.", "It cost $500,000."),
            ("It's fifty grand now.", "It's $50,000 now.", "It's $50,000 now."),
        ])
    }

    func testAmountThatStartsWithAPointStaysAFraction() {
        assertRepairs([
            ("The deposit was $.50.", "The deposit was $0.50.", "The deposit was $0.50."),
            ("Gum costs .99 there.", "Gum costs $0.99 there.", "Gum costs $0.99 there."),
        ])
    }

    func testDictatedCurrencyCodeKeepsTheCurrency() {
        assertRepairs([
            ("Send 200 EUR to Marc.", "Send €200 to Marc.", "Send €200 to Marc."),
            ("Send USD 200 to Marc.", "Send $200 to Marc.", "Send $200 to Marc."),
            ("It's fifty reais.", "It's R$50.", "It's R$50."),
            ("I took 20 top players.", "I took $20 top players.", "I took 20 top players."),
        ])
    }

    func testRangeWithOneScaleKeepsBothPrices() {
        assertRepairs([
            ("The price is 3 to 4 thousand dollars.", "The price is $3,000 to $4,000.", "The price is $3,000 to $4,000."),
            ("It's between 30 and 40 thousand dollars.", "It's between $30,000 and $40,000.", "It's between $30,000 and $40,000."),
        ])
    }

    func testRewriteDecidesWhetherANumberAfterAnAmountIsItsCents() {
        assertRepairs([
            (
                "Adults pay 20 dollars 12 for kids and 15 for seniors.",
                "Adults pay $20, $12 for kids, and $15 for seniors.",
                "Adults pay $20, $12 for kids, and $15 for seniors."
            ),
            ("It was three dollars 50 of us went.", "It was $3. 50 of us went.", "It was $3. 50 of us went."),
            ("Gas was three dollars nineteen yesterday.", "Gas was $3.19 yesterday.", "Gas was $3.19 yesterday."),
        ])
    }

    func testShortPriceBesideOneWithCentsCanStillBeHundreds() {
        assertRepairs([
            (
                "The snack was a dollar fifty and the rent is twelve fifty.",
                "The snack was $1.50 and the rent is $1,250.",
                "The snack was $1.50 and the rent is $1,250."
            ),
        ])
    }

    func testShortPriceIsReadWithCentsWhenTheRewriteDropsThoseOfAnother() {
        assertRepairs([
            (
                "Milk used to be a dollar ninety nine and now it's like four fifty.",
                "Milk used to be $199 and now it's like $450.",
                "Milk used to be $1.99 and now it's like $4.50."
            ),
        ])
    }

    func testNumberThatLosesItsCurrencyIsWrittenAsDictated() {
        assertRepairs([
            ("It happened in 1998.", "It happened in $1,998.", "It happened in 1998."),
            ("It's 90 now.", "It's US$90 now.", "It's 90 now."),
        ])
    }

    func testWordsThatAreRarelyAboutMoneyDoNotKeepACurrency() {
        assertRepairs([
            ("The store opens at 9.", "The store opens at $9.", "The store opens at 9."),
            ("The hand count was 45.", "The hand count was $45.", "The hand count was 45."),
            ("We won 45 to 30.", "We won $45 to $30.", "We won 45 to 30."),
        ])
    }

    func testWordsAboutWorthAndCostKeepACurrency() {
        assertRepairs([
            ("It's valued at 4100.", "It's valued at $4,100.", "It's valued at $4,100."),
            ("It's worth about 900.", "It's worth about $900.", "It's worth about $900."),
            ("The estimate is 18000.", "The estimate is $18,000.", "The estimate is $18,000."),
            ("The mortgage is 2100.", "The mortgage is $2,100.", "The mortgage is $2,100."),
            ("The fare was 45.", "The fare was $45.", "The fare was $45."),
            ("He left a tip of 20.", "He left a tip of $20.", "He left a tip of $20."),
            ("The lab gave me a stipend of 1500.", "The lab gave me a stipend of $1,500.", "The lab gave me a stipend of $1,500."),
        ])
    }

    func testSentenceBeforeOnlyCountsWithoutAnotherSubject() {
        assertRepairs([
            ("The deposit was paid. My flight is 204.", "The deposit was paid. My flight is $204.", "The deposit was paid. My flight is 204."),
            ("How much was the deposit? About 900.", "How much was the deposit? About $900.", "How much was the deposit? About $900."),
        ])
    }

    func testAmountThatIsOnlyPartlyReadStaysAsTheModelWroteIt() {
        assertRepairs([
            ("Rent is 1.5k.", "Rent is $1.5k.", "Rent is $1.5k."),
            ("The house costs 1.2M dollars.", "The house costs $1.2M.", "The house costs $1.2M."),
            ("I paid 1.5k and then 90 dollars.", "I paid $1.5k and then $90.", "I paid $1.5k and then $90."),
            ("It costs two thirds of a dollar.", "It costs $0.67.", "It costs $0.67."),
        ])
    }

    func testNumberThatLosesItsCurrencyKeepsItsPartsAndPoint() {
        assertRepairs([
            ("It's three and three quarters now.", "It's $3.75 now.", "It's three and three quarters now."),
            ("We're up to a quarter of a million now.", "We're up to $250,000 now.", "We're up to a quarter of a million now."),
            ("The tank is two thirds full.", "The tank is $0.67 full.", "The tank is two thirds full."),
            ("I need .5 inches.", "I need $0.50 inches.", "I need .5 inches."),
            ("He batted .300 last year.", "He batted $300 last year.", "He batted .300 last year."),
            ("Mix 1½ cups of flour.", "Mix $1½ cups of flour.", "Mix 1½ cups of flour."),
        ])
    }

    func testScaleSaidOnceIsWrittenWithBothNumbersWithoutACurrency() {
        assertRepairs([
            ("Two or three hundred people came.", "$200 or $300 people came.", "200 or 300 people came."),
            ("The stadium holds 40 to 50 thousand.", "The stadium holds $40,000 to $50,000.", "The stadium holds 40,000 to 50,000."),
        ])
    }

    func testNounAtTheStartNamesItsNumberUnlessItIsAboutMoney() {
        assertRepairs([
            (
                "Room 214 is booked for 3 nights at 150 dollars a night.",
                "Room $214 is booked for 3 nights at $150 a night.",
                "Room 214 is booked for 3 nights at $150 a night."
            ),
            ("Rent 900 is due and page 12 is missing.", "Rent $900 is due and page $12 is missing.", "Rent $900 is due and page 12 is missing."),
        ])
    }

    func testNumberThatSaysWhatAPersonIsIsNotAPrice() {
        assertRepairs([
            ("He's 42 and makes 80 grand.", "He's $42 and makes $80,000.", "He's 42 and makes $80,000."),
            ("I'm almost 42 and I paid 90 dollars.", "I'm almost $42 and I paid $90.", "I'm almost 42 and I paid $90."),
            ("He's 500 behind on rent.", "He's $500 behind on rent.", "He's $500 behind on rent."),
        ])
    }

    func testMoneyThatIsGivenOrPromisedKeepsACurrency() {
        assertRepairs([
            ("My donation was 200.", "My donation was $200.", "My donation was $200."),
            ("My insurance is 120 a month.", "My insurance is $120 a month.", "My insurance is $120 a month."),
            ("I invested 5000 last year.", "I invested $5,000 last year.", "I invested $5,000 last year."),
        ])
    }

    func testRightAmountIsNotTakenForAnInventedOne() {
        assertRepairs([
            ("The rent is 33 and a half thousand euros.", "The rent is €33,500.", "The rent is €33,500."),
            ("It costs two and three quarter million dollars.", "It costs $2.75 million.", "It costs $2.75 million."),
            ("The rent is 63462 dollars and 63 cents.", "The rent is $63,462.63.", "The rent is $63,462.63."),
        ])
    }
}
