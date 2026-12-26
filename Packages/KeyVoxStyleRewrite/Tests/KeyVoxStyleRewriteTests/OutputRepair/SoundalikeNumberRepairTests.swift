import XCTest
@testable import KeyVoxStyleRewrite

final class SoundalikeNumberRepairTests: LinguisticAnalyzerTestCase {
    func testKeepsNumberThatSoundsLikeTheDictatedWord() {
        assertRepaired("She adopted to kittens.", "She adopted two kittens.", "She adopted two kittens.")
        assertRepaired("Grab the won by the door.", "Grab the one by the door.", "Grab the one by the door.")
        assertRepaired("The motion passed ate to for today.", "The motion passed eight to four today.", "The motion passed eight to four today.")
        assertRepaired("She adopted to kittens.", "She adopted 2 kittens.", "She adopted two kittens.")
    }

    func testKeepsLongerNumberWithASoundalikePart() {
        assertRepaired("They planted for thousand trees.", "They planted 4,000 trees.", "They planted 4,000 trees.")
        assertRepaired("Meet me at to 30 today.", "Meet me at 2:30 today.", "Meet me at 2:30 today.")
    }

    func testReadsANumberTheModelTurnedIntoASoundalikeWordAsThatWord() {
        assertRepaired("I paid four ten dollars of gas.", "I paid for ten dollars of gas.", "I paid for $10 of gas.")
    }

    func testUndoesNumbersThatDoNotSoundLikeTheDictatedWord() {
        assertRepaired("She adopted to kittens.", "She adopted three kittens.", "She adopted to kittens.")
        assertRepaired("Grab the red by the door.", "Grab the one by the door.", "Grab the red by the door.")
    }

    func testUndoesAnInventedNumberNextToASoundalike() {
        assertRepaired("We went to go home.", "We went two five home.", "We went to go home.")
        assertRepaired("She drove to Boston yesterday.", "She drove 2,345 Boston yesterday.", "She drove to Boston yesterday.")
        assertRepaired("She adopted to kittens.", "She adopted two and two kittens.", "She adopted to kittens.")
    }

    func testUndoesASoundalikeNumberInAnotherPlace() {
        assertRepaired("She went to see their dogs.", "She went with her two dogs.", "She went to see their dogs.")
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
