import Foundation
import XCTest
@testable import KeyVoxStyleRewrite

final class NumberPresentationRepairTests: LinguisticAnalyzerTestCase {
    func testKeepsDatesWrittenInDigits() {
        assertRepairs([
            (
                original: "The lease starts october twelfth twenty thirty one.",
                rewritten: "The lease starts October 12, 2031.",
                repaired: "The lease starts October 12, 2031."
            ),
            (
                original: "Her birthday is june 4 so book a table.",
                rewritten: "Her birthday is June 4, so book a table.",
                repaired: "Her birthday is June 4, so book a table."
            ),
        ])
    }

    func testKeepsLargeAmountsWithTheirScaleWord() {
        assertRepairs([
            (
                original: "Around four million visitors came through.",
                rewritten: "Around 4 million visitors came through.",
                repaired: "Around 4 million visitors came through."
            ),
            (
                original: "The bridge cost them seven million in the end.",
                rewritten: "The bridge cost them 7 million in the end.",
                repaired: "The bridge cost them 7 million in the end."
            ),
            (
                original: "The bridge cost them six to seven million in the end.",
                rewritten: "The bridge cost them 6 to 7 million in the end.",
                repaired: "The bridge cost them 6 to 7 million in the end."
            ),
        ])
    }

    func testKeepsHeightsInFeetAndInches() {
        assertRepairs([
            (
                original: "My cousin is five foot nine.",
                rewritten: "My cousin is 5'9.",
                repaired: "My cousin is 5'9."
            ),
            (
                original: "The shelf is seven by eight inches.",
                rewritten: "The shelf is 7\" by 8\".",
                repaired: "The shelf is 7\" by 8\"."
            ),
        ])
    }

    func testKeepsClockTimesInDigits() {
        assertRepairs([
            (
                original: "The bakery opens at 7 or 8 on Sundays.",
                rewritten: "The bakery opens at 7 or 8 on Sundays.",
                repaired: "The bakery opens at 7 or 8 on Sundays."
            ),
            (
                original: "Practice should start at five, not four.",
                rewritten: "Practice should start at 5, not 4.",
                repaired: "Practice should start at 5, not 4."
            ),
        ])
    }

    func testKeepsRoomAndRouteNumbersInDigits() {
        assertRepairs([
            (
                original: "The meeting moved to room three.",
                rewritten: "The meeting moved to room 3.",
                repaired: "The meeting moved to room 3."
            ),
            (
                original: "Take route 6 until the bridge.",
                rewritten: "Take route 6 until the bridge.",
                repaired: "Take route 6 until the bridge."
            ),
        ])
    }

    func testReplacesWholeNumberSaidWithAnArticle() {
        assertRepairs([
            (
                original: "We sold a hundred and forty six tickets.",
                rewritten: "We sold a hundred and forty six tickets.",
                repaired: "We sold 146 tickets."
            ),
            (
                original: "The barn holds a hundred thirty two goats.",
                rewritten: "The barn holds a hundred thirty two goats.",
                repaired: "The barn holds 132 goats."
            ),
            (
                original: "The barn holds a hundred thirty-two goats.",
                rewritten: "The barn holds a hundred thirty-two goats.",
                repaired: "The barn holds 132 goats."
            ),
        ])
    }

    func testKeepsDigitGroupingAroundLowLeadingNumber() {
        assertRepairs([
            (
                original: "Ship it to 2,058 Willow Lane.",
                rewritten: "Ship it to 2058 Willow Lane.",
                repaired: "Ship it to 2,058 Willow Lane."
            ),
            (
                original: "The final count is two thousand four hundred and twelve.",
                rewritten: "The final count is 2,412.",
                repaired: "The final count is 2,412."
            ),
        ])
    }

    func testKeepsTheCorrectedNumberAfterASelfCorrection() {
        assertRepairs([
            (
                original: "He worked there forty years forty three actually.",
                rewritten: "He worked there 43 years.",
                repaired: "He worked there 43 years."
            ),
        ])
    }

    func testKeepsTheCorrectedClockTime() {
        assertRepairs([
            (
                original: "The bakery opens at 7:30 AM, actually I mean 8.",
                rewritten: "The bakery opens at 8:00 AM.",
                repaired: "The bakery opens at 8:00 AM."
            ),
            (
                original: "The bakery opens at 7:30 AM, actually I mean 8:30.",
                rewritten: "The bakery opens at 8:30 AM.",
                repaired: "The bakery opens at 8:30 AM."
            ),
            (
                original: "The bakery opens at 7 AM, actually seven thirty.",
                rewritten: "The bakery opens at 7:30.",
                repaired: "The bakery opens at 7:30."
            ),
            (
                original: "7:30 AM works for me, actually I mean 8.",
                rewritten: "8:00 AM works for me.",
                repaired: "8:00 AM works for me."
            ),
        ])
    }

    func testKeepsBodyWeightInPounds() {
        assertRepairs([
            (
                original: "The puppy weighs about seven pounds now.",
                rewritten: "The puppy weighs about 7 pounds now.",
                repaired: "The puppy weighs about seven pounds now."
            ),
        ])
    }

    func testKeepsClockTimesSaidByTheirDistanceToTheHour() {
        assertRepairs([
            (
                original: "The ferry leaves at half past nine.",
                rewritten: "The ferry leaves at 9:30.",
                repaired: "The ferry leaves at 9:30."
            ),
            (
                original: "The ferry leaves at quarter to eight.",
                rewritten: "The ferry leaves at 7:45.",
                repaired: "The ferry leaves at 7:45."
            ),
            (
                original: "The ferry leaves at half past nine.",
                rewritten: "The ferry leaves at 8:30.",
                repaired: "The ferry leaves at 9:30."
            ),
        ])
    }

    func testNeverMixesTwoFormsOfAFullHour() {
        assertRepairs([
            (
                original: "The gym closes at 9:00 PM on Friday.",
                rewritten: "The gym closes at 9 PM on Friday.",
                repaired: "The gym closes at 9 PM on Friday."
            ),
            (
                original: "Call the gym after 4:00 PM.",
                rewritten: "Call the gym after 4 PM.",
                repaired: "Call the gym after 4 PM."
            ),
            (
                original: "The gym closes at 9:20 PM on Friday.",
                rewritten: "The gym closes at 9 PM on Friday.",
                repaired: "The gym closes at 9:20 PM on Friday."
            ),
        ])
    }

    func testRestoresTheNumberTheSpeakerKept() {
        assertRepairs([
            (
                original: "Order thirty lamps this week, not sixty.",
                rewritten: "Order 60 lamps this week.",
                repaired: "Order 30 lamps this week."
            ),
            (
                original: "Order thirty lamps instead of sixty.",
                rewritten: "Order 60 lamps.",
                repaired: "Order 30 lamps."
            ),
            (
                original: "Order thirty lamps rather than sixty.",
                rewritten: "Order 60 lamps.",
                repaired: "Order 30 lamps."
            ),
        ])
    }

    func testKeepsOnlyTheCorrectedPrice() {
        assertRepairs([
            (
                original: "They want six hundred, scratch that, seven hundred and twenty dollars.",
                rewritten: "They want $720.",
                repaired: "They want $720."
            ),
        ])
    }

    func testKeepsPricesOfAScaleSaidOnce() {
        assertRepairs([
            (
                original: "A used boat runs between five and 9,000 dollars.",
                rewritten: "A used boat runs between $5,000 and $9,000.",
                repaired: "A used boat runs between $5,000 and $9,000."
            ),
            (
                original: "A used boat runs five to nine thousand dollars.",
                rewritten: "A used boat runs $5,000 to $9,000.",
                repaired: "A used boat runs $5,000 to $9,000."
            ),
            (
                original: "A used boat runs five to nine thousand dollars.",
                rewritten: "A used boat runs $5,000 to 9,000.",
                repaired: "A used boat runs $5,000 to 9,000."
            ),
        ])
    }

    func testKeepsPricesFromBecomingTimes() {
        assertRepairs([
            (
                original: "Got plums at the market on Friday for $7.40.",
                rewritten: "Got plums at the market on Friday for $7.40.",
                repaired: "Got plums at the market on Friday for $7.40."
            ),
        ])
    }

    func testKeepsAddressApartFromAPrice() {
        assertRepairs([
            (
                original: "The roof at three hundred eighty six Willow Lane comes to 5,100 dollars.",
                rewritten: "The roof at 386 Willow Lane comes to $5,100.",
                repaired: "The roof at 386 Willow Lane comes to $5,100."
            ),
        ])
    }

    func testKeepsPoundsThatCouldBeAWeight() {
        assertRepairs([
            (
                original: "The trailer weighs three thousand pounds.",
                rewritten: "The trailer weighs 3,000 pounds.",
                repaired: "The trailer weighs 3,000 pounds."
            ),
            (
                original: "It cost sixty five pounds and twenty pence.",
                rewritten: "It cost 65 pounds and 20 pence.",
                repaired: "It cost £65.20."
            ),
        ])
    }

    func testWritesAScaleWordOnlyWhenOneWasSaid() {
        assertRepairs([
            (
                original: "Ticket number 7000000 is closed.",
                rewritten: "Ticket number 7000001 is closed.",
                repaired: "Ticket number 7000000 is closed."
            ),
        ])
    }

    func testSpellsOutALowCountBeforeAComparison() {
        assertRepairs([
            (
                original: "Sweep the floor one more time.",
                rewritten: "Sweep the floor 1 more time.",
                repaired: "Sweep the floor one more time."
            ),
        ])
    }

    func testKeepsPricesNextToAPriceWithAScaleWord() {
        assertRepairs([
            (
                original: "The mill sold for six to nine million dollars.",
                rewritten: "The mill sold for $6 to $9 million.",
                repaired: "The mill sold for $6 to $9 million."
            ),
            (
                original: "They kept seven hundred of the four million dollars.",
                rewritten: "They kept $700 of the $4 million.",
                repaired: "They kept $700 of the $4 million."
            ),
        ])
    }

    func testReadsAnAmountSaidWithAnArticleAsOnePrice() {
        assertRepairs([
            (
                original: "The sofa was a thousand three hundred dollars.",
                rewritten: "The sofa was $1,300.",
                repaired: "The sofa was $1,300."
            ),
            (
                original: "The sofa was a hundred and eighty dollars.",
                rewritten: "The sofa was $180.",
                repaired: "The sofa was $180."
            ),
            (
                original: "The sofa was a hundred eighty dollars.",
                rewritten: "The sofa was $180.",
                repaired: "The sofa was $180."
            ),
        ])
    }

    func testKeepsJoinedAmountsApart() {
        assertRepairs([
            (
                original: "Collect fifteen and forty dollars.",
                rewritten: "Collect 15 and $40.",
                repaired: "Collect 15 and $40."
            ),
            (
                original: "Entry is between twelve and eighteen dollars.",
                rewritten: "Entry is between 12 and 18 dollars.",
                repaired: "Entry is between 12 and 18 dollars."
            ),
        ])
    }

    func testReadsAScoreAsTwoNumbers() {
        assertRepairs([
            (
                original: "The hawks led fifteen to eight by seven twenty.",
                rewritten: "The Hawks led 15-8 by 7:20.",
                repaired: "The Hawks led 15-8 by 7:20."
            ),
            (
                original: "The hawks led fifteen to eight.",
                rewritten: "The Hawks led 15 to 8.",
                repaired: "The Hawks led 15 to 8."
            ),
        ])
    }

    func testKeepsClockTimesAroundNoonAndMidnight() {
        assertRepairs([
            (
                original: "Boarding starts at ten minutes to noon.",
                rewritten: "Boarding starts at 11:50.",
                repaired: "Boarding starts at 11:50."
            ),
            (
                original: "Boarding starts at twenty five past midnight.",
                rewritten: "Boarding starts at 12:25.",
                repaired: "Boarding starts at 12:25."
            ),
            (
                original: "Boarding starts at eight minutes to noon.",
                rewritten: "Boarding starts at 11:40.",
                repaired: "Boarding starts at eight minutes to noon."
            ),
        ])
    }

    private func assertRepairs(
        _ cases: [(original: String, rewritten: String, repaired: String)],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for testCase in cases {
            let output = OutputRepair.repairModelOutput(original: testCase.original, rewritten: testCase.rewritten)
            XCTAssertEqual(output, testCase.repaired, file: file, line: line)
        }
    }
}
