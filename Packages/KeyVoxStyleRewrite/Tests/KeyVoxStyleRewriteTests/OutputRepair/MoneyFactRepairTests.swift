import Foundation
import XCTest
@testable import KeyVoxStyleRewrite

final class MoneyFactRepairTests: LinguisticAnalyzerTestCase {
    func testRewriteRepairRepairsSplitDollarsAndCentsAmount() {
        let output = OutputRepair.repairModelOutput(
            original: "I think it was fifty seven dollars and fifty cents.",
            rewritten: "I think it was $57 and $50."
        )

        XCTAssertEqual(output, "I think it was $57.50.")
    }

    func testRewriteRepairRepairsSplitDollarsAndCentsAmountWithFillerBeforeCents() {
        let output = OutputRepair.repairModelOutput(
            original: "I think it was forty seven dollars and like fifty cents.",
            rewritten: "I think it was $47 and $47."
        )

        XCTAssertEqual(output, "I think it was $47.50.")
    }

    func testRewriteRepairPreservesSeparateMoneyFactsAcrossConjunction() {
        let output = OutputRepair.repairModelOutput(
            original: "I paid five dollars and she paid two.",
            rewritten: "I paid $5 and she paid $2."
        )

        XCTAssertEqual(output, "I paid $5 and she paid $2.")
    }

    func testRewriteRepairDoesNotDuplicateRepairedSplitMoneyAmount() {
        let output = OutputRepair.repairModelOutput(
            original: "It's probably like forty seven dollars and like fifty cents.",
            rewritten: "It's probably like $47 and like $47."
        )

        XCTAssertEqual(output, "It's probably like $47.50.")
    }

    func testRewriteRepairRemovesRedundantMinorUnitAfterDecimalMoneyAmount() {
        let output = OutputRepair.repairModelOutput(
            original: "That was four dollars and ninety nine cents.",
            rewritten: "That was $4.99 cents."
        )

        XCTAssertEqual(output, "That was $4.99.")
    }

    func testRewriteRepairConsumesCompleteUnformattedDollarsAndCentsPhrase() {
        let original = "That was four dollars and ninety nine cents."
        let output = OutputRepair.repairModelOutput(
            original: original,
            rewritten: original
        )

        XCTAssertEqual(output, "That was $4.99.")
    }

    func testRewriteRepairPreservesPossessiveDeterminerBeforeUnformattedMoney() {
        let original = "I spent my four dollars."
        let output = OutputRepair.repairModelOutput(
            original: original,
            rewritten: original
        )

        XCTAssertEqual(output, "I spent my $4.")
    }

    func testRewriteRepairPreservesDecimalMoneyAmount() {
        let output = OutputRepair.repairModelOutput(
            original: "I paid five point three dollars.",
            rewritten: "I paid $5.3."
        )

        XCTAssertEqual(output, "I paid $5.3.")
    }

    func testRewriteRepairRepairsChangedMoneyAmountWhenCurrencyMatches() {
        let output = OutputRepair.repairModelOutput(
            original: "That should be fifty five euros.",
            rewritten: "That should be €5."
        )

        XCTAssertEqual(output, "That should be €55.")
    }

    func testRewriteRepairRepairsChangedCompositeMoneyAmountFromOriginalDictation() {
        let output = OutputRepair.repairModelOutput(
            original: "That was nine hundred and two dollars.",
            rewritten: "That was $2."
        )

        XCTAssertEqual(output, "That was $902.")
    }

    func testRewriteRepairRepairsMixedSpokenAndGroupedMoneyEvidence() {
        let original = "The company was making a hundred and 5,000 dollars a year."
        let rewrittenOutputs = [
            "The company was making $5,000 a year.",
            "The company was making $1,500 a year.",
            "The company was making $100 and $500 a year.",
            "The company was making a hundred and $5,000 a year.",
            original,
        ]

        for rewritten in rewrittenOutputs {
            let output = OutputRepair.repairModelOutput(
                original: original,
                rewritten: rewritten
            )

            XCTAssertEqual(output, "The company was making $105,000 a year.")
        }
    }

    func testRewriteRepairRepairsMultipleChangedMoneyAmountsFromOriginalDictation() {
        let output = OutputRepair.repairModelOutput(
            original: "The budget is five thousand twenty two dollars, and the backup estimate is six thousand one hundred.",
            rewritten: "The budget is $22,022, and the backup estimate is $22,100."
        )

        XCTAssertEqual(output, "The budget is $5,022, and the backup estimate is $6,100.")
    }

    func testRewriteRepairPreservesCommaGroupedMoneyAmountsFromOriginalDictation() {
        let output = OutputRepair.repairModelOutput(
            original: "That was probably like 6,500 dollars, but I think I owed him 1,500 bucks, and he's paid me at least seventy-five dollars since then.",
            rewritten: "That was probably $6,500 but I think I owed him $1,500 and he's paid me at least $75 since then."
        )

        XCTAssertEqual(output, "That was probably $6,500 but I think I owed him $1,500 and he's paid me at least $75 since then.")
    }

    func testRewriteRepairKeepsAPStyleDayCountAfterMoneyAmount() {
        let output = OutputRepair.repairModelOutput(
            original: "I would have spent fifty dollars seven days ago.",
            rewritten: "I would have spent $50 seven days ago."
        )

        XCTAssertEqual(output, "I would have spent $50 seven days ago.")
    }

    func testRewriteRepairKeepsAPStyleMathOperandAfterMoneyAmount() {
        let output = OutputRepair.repairModelOutput(
            original: "I don't know, that's probably three dollars multiplied by four.",
            rewritten: "I don't know, that's probably $3 multiplied by four."
        )

        XCTAssertEqual(output, "I don't know, that's probably $3 multiplied by four.")
    }

    func testRewriteRepairRepairsMathMoneyOperandDrift() {
        let output = OutputRepair.repairModelOutput(
            original: "I don't know, that's probably 3 * 4 dollars.",
            rewritten: "I don't know, that's probably 3 * $34."
        )

        XCTAssertEqual(output, "I don't know, that's probably 3 * $4.")
    }

    func testRewriteRepairDoesNotAddSeparateNumbersToMoneyAmount() {
        assertRepairKeeps([
            ("It starts at five thirty and it's ten bucks.", "It starts at 5:30 and it's $10."),
            ("It starts at six forty five and tickets are twenty five dollars.", "It starts at 6:45 and tickets are $25."),
            ("It opens at eight or nine and costs fifteen dollars.", "It opens at eight or nine and costs $15."),
        ])
    }

    func testRewriteRepairKeepsMoneyAmountWhenDictatedAmountIsOnlyPartlyReadable() {
        assertRepairKeeps([
            ("It was four fifty bucks.", "It was $450."),
            ("It was four fifty bucks.", "It was $4.50."),
            ("It was a couple hundred and twenty dollars.", "It was $220."),
            ("It was one oh five dollars.", "It was $105."),
            ("It was 2.50 dollars.", "It was $2.50."),
        ])
    }

    func testRewriteRepairKeepsAmountsWrittenWithMagnitude() {
        assertRepairKeeps([
            ("We made a million dollars last year.", "We made $1 million last year."),
            ("We made two million dollars last year.", "We made $2 million last year."),
            ("He makes two hundred thousand dollars a year.", "He makes $200k a year."),
            ("We made a million dollars and spent two hundred.", "We made $1 million and spent $200."),
        ])
    }

    func testRewriteRepairKeepsFractionsOfAnAmount() {
        assertRepairKeeps([
            ("The house sold for half a million dollars.", "The house sold for $500,000."),
            ("The house sold for a quarter of a million dollars.", "The house sold for $250,000."),
        ])
    }

    func testRewriteRepairKeepsUnformattedAmountsAfterArticle() {
        assertRepairKeeps([
            ("Can you break a hundred dollar bill?", "Can you break a hundred dollar bill?"),
            ("I feel like a million bucks today.", "I feel like a million bucks today."),
            ("I have a five dollar bill and lunch was twenty.", "I have a five dollar bill and lunch was $20."),
        ])
    }

    func testRewriteRepairKeepsSecondAmountWithoutCurrencyUnit() {
        assertRepairKeeps([
            ("I paid a hundred and fifty dollars and she paid two hundred.", "I paid $150 and she paid $200."),
            ("I paid five dollars and fifty cents and she paid two.", "I paid $5.50 and she paid $2."),
            ("Coffee is five dollars and the cake is four fifty.", "Coffee is $5 and the cake is $4.50."),
            ("The first is ten dollars and the second is two and a half.", "The first is $10 and the second is $2.50."),
            ("Lunch was ten dollars and dinner was a couple hundred.", "Lunch was $10 and dinner was $200."),
        ])
    }

    func testRewriteRepairKeepsRangesAndGroupedAmounts() {
        assertRepairKeeps([
            ("It's ten to fifteen dollars.", "It's $10-15."),
            ("It's fifteen or twenty dollars.", "It's $15 or 20."),
            ("It's between ten and fifteen dollars.", "It's between $10 and 15."),
            ("It's five to six hundred dollars.", "It's $500-600."),
            ("It cost one thousand, two hundred dollars.", "It cost $1,200."),
            ("It cost 5 thousand dollars.", "It cost $5,000."),
        ])
    }

    func testRewriteRepairRepairsAmountNextToOtherNumbers() {
        let cases = [
            (
                original: "I paid twenty dollars and she paid thirty for two tickets.",
                rewritten: "I paid $20 and she paid $20 for two tickets.",
                expected: "I paid $20 and she paid $30 for two tickets."
            ),
            (
                original: "I gave five dollars to ten people.",
                rewritten: "I gave $10 to 10 people.",
                expected: "I gave $5 to 10 people."
            ),
        ]
        for (original, rewritten, expected) in cases {
            XCTAssertEqual(OutputRepair.repairModelOutput(original: original, rewritten: rewritten), expected)
        }
    }

    func testRewriteRepairFormatsCompositeAmountAfterArticle() {
        let cases = [
            ("It was a hundred and fifty bucks.", "It was $150."),
            ("I paid a hundred and fifty dollar fine.", "I paid a $150 fine."),
        ]
        for (original, expected) in cases {
            XCTAssertEqual(OutputRepair.repairModelOutput(original: original, rewritten: original), expected)
        }
    }

    func testRewriteRepairKeepsCurrencyWhenRepairedAmountHasFewerDigits() {
        let output = OutputRepair.repairModelOutput(
            original: "It cost five hundred dollars.",
            rewritten: "It cost $1,500."
        )

        XCTAssertEqual(output, "It cost $500.")
    }

    func testRewriteRepairRepairsDriftFromCompositeSpokenAmounts() {
        let amounts = [
            ("a hundred and twenty", "$120"),
            ("twelve hundred and thirty", "$1230"),
            ("three million two hundred and ten thousand", "$3210000"),
        ]
        for (spoken, expected) in amounts {
            let output = OutputRepair.repairModelOutput(
                original: "It cost \(spoken) dollars.",
                rewritten: "It cost $7."
            )

            XCTAssertEqual(output, "It cost \(expected).")
        }
    }

    private func assertRepairKeeps(_ cases: [(original: String, rewritten: String)]) {
        for (original, rewritten) in cases {
            XCTAssertEqual(OutputRepair.repairModelOutput(original: original, rewritten: rewritten), rewritten)
        }
    }

    func testJoinsPriceTheModelSplitIntoDollarsAndCents() {
        let cases = [
            ("The repair came to $121.88.", "The repair came to $121, and $21.88.", "The repair came to $121.88."),
            ("The rent is $900.25 now.", "The rent is $900 and $25 now.", "The rent is $900.25 now."),
            (
                "Lunch was $5.20, dinner was $5, and $20 for the cab.",
                "Lunch was $5.20, dinner was $5, and $20 for the cab.",
                "Lunch was $5.20, dinner was $5, and $20 for the cab."
            ),
        ]

        for (original, rewritten, repaired) in cases {
            XCTAssertEqual(OutputRepair.repairModelOutput(original: original, rewritten: rewritten), repaired)
        }
    }
}
