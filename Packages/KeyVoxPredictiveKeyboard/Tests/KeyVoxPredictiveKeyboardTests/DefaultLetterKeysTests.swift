import XCTest
import KeyVoxTypingSimulation
@testable import KeyVoxPredictiveKeyboard

/// A computer that typed on one keyboard's keys and goes back to the default ones gives what a new
/// computer gives.
final class DefaultLetterKeysTests: XCTestCase {
    private let language = TypingLanguage.english
    private let texts = ["ilne", "hwa", "iknd", "i am ogin", "see teh", "whtch", "hello", "wprk"]

    func testAResetComputerTypesAsANewOne() throws {
        let computer = PredictionComputer(engine: try PredictiveEngine(language: language))
        let new = try results(of: computer)

        let layout = KeyboardLayoutModel(language: language)
        let mirroredKeys = layout.predictionGeometry.map { key in
            PredictionKeyGeometry(
                character: key.character,
                frame: key.frame.offsetBy(dx: layout.keyboardSize.width - 2 * key.frame.midX, dy: 0)
            )
        }
        computer.updateKeyboardGeometry(
            mirroredKeys,
            spaceBars: layout.spaceBarFrames,
            keyboardSize: layout.keyboardSize
        )
        XCTAssertNotEqual(try results(of: computer), new, "the keys must make a difference")

        computer.resetKeyboardGeometry()
        XCTAssertEqual(try results(of: computer), new)
    }

    private func results(of computer: PredictionComputer) throws -> [SuggestionBar] {
        try texts.map { try computer.compute(PredictiveTypingSession(language: language).request(textBeforeCursor: $0)).bar }
    }
}
