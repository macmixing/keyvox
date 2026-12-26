import XCTest
@testable import KeyVoxStyleRewrite

final class SoundalikeNumberRepairTests: LinguisticAnalyzerTestCase {
    func testKeepsNumberWhereTheDictatedWordDoesNotFit() {
        assertRepaired("Grab the won by the door.", "Grab the one by the door.", "Grab the one by the door.")
        assertRepaired("Water it every ate days.", "Water it every eight days.", "Water it every eight days.")
        assertRepaired("She fed for of them.", "She fed four of them.", "She fed four of them.")
        assertRepaired("We saw too or three deer.", "We saw two or three deer.", "We saw two or three deer.")
        assertRepaired("She adopted too kittens.", "She adopted 2 kittens.", "She adopted two kittens.")
        assertRepaired("The plan calls for to ladders.", "The plan calls for two ladders.", "The plan calls for two ladders.")
    }

    func testUndoesNumberWhereTheDictatedWordFits() {
        assertRepaired("I need to go home.", "I need 2 go home.", "I need to go home.")
        assertRepaired("This is for you.", "This is 4 you.", "This is for you.")
        assertRepaired("We won the game.", "We one the game.", "We won the game.")
        assertRepaired("Another won the game.", "Another one the game.", "Another won the game.")
        assertRepaired("This is for kids and parents.", "This is four kids and parents.", "This is for kids and parents.")
        assertRepaired("Explain what it is for to customers.", "Explain what it is for two customers.", "Explain what it is for to customers.")
    }

    func testKeepsDictatedNumberNextToASoundalike() {
        assertRepaired("Lunch for four dollars.", "Lunch: $4.", "Lunch: $4.")
        assertRepaired("Set it to two percent.", "Set it: 2%.", "Set it: 2%.")
        assertRepaired("Push lunch to two in the afternoon.", "Push lunch: 2 PM.", "Push lunch: 2 PM.")
        assertRepaired(
            "Coffee for four dollars. Tea for four pounds.",
            "- Coffee: $4\n- Tea: £4",
            "- Coffee: $4\n- Tea: £4"
        )
    }

    func testNeverJoinsASoundalikeWithADictatedNumber() {
        assertRepaired("It costs to fifty dollars.", "It costs $250.", "It costs $50.")
        assertRepaired("Raise it to fifty.", "Raise it by 250.", "Raise it to 50.")
        assertRepaired("Move the call to ten thirty.", "Move the call 2:10.", "Move the call to 10:30.")
    }

    func testUndoesNumbersTheDictatedWordsDoNotExplain() {
        assertRepaired("Grab the won by the door.", "Grab the two by the door.", "Grab the won by the door.")
        assertRepaired("She adopted too kittens.", "She adopted two and two kittens.", "She adopted too kittens.")
        assertRepaired("She drove to Boston yesterday.", "She drove 2,345 Boston yesterday.", "She drove to Boston yesterday.")
    }

    func testDoesNotCountANumberTheModelTurnedIntoASoundalikeWord() {
        assertRepaired("The total comes two forty dollars now.", "The total comes to $40 now.", "The total comes to $40 now.")
    }

    private func assertRepaired(
        _ original: String,
        _ rewritten: String,
        _ expected: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(
            OutputRepair.repairModelOutput(original: original, rewritten: rewritten),
            expected,
            file: file,
            line: line
        )
    }
}
