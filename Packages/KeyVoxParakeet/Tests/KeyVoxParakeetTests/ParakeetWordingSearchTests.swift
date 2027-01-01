import XCTest
@testable import KeyVoxParakeet

final class ParakeetWordingSearchTests: XCTestCase {
    private let blank: Int32 = 9

    func testFindsTheLikeliestWayToWriteTheTokens() throws {
        var random = SeededNumbers()
        for _ in 0..<40 {
            let tokens = [Int32](repeating: 0, count: 3).map { _ in Int32(random.next(below: 4)) }
            let predictions = (0..<4).map { _ in (0...tokens.count).map { _ in prediction(&random) } }
            let search = ParakeetWordingSearch(tokens: tokens, blankToken: blank, frameCount: predictions.count)
            let expected = likeliest(tokens, predictions, frame: 0, writtenCount: 0)
            let found = search.bestLogProbability(minimum: -1_000) { predictions[$0][$1] }
            XCTAssertEqual(try XCTUnwrap(found), expected, accuracy: 1e-4)
            XCTAssertNil(search.bestLogProbability(minimum: expected + 0.01) { predictions[$0][$1] })
        }
    }

    func testAnUnlikelyWordingIsGivenUpEarly() {
        let unlikely = ParakeetWordingSearch.Prediction(tokenIDs: [1, blank], logProbabilities: [-9, -9], duration: 1)
        let search = ParakeetWordingSearch(tokens: [1, 1, 1], blankToken: blank, frameCount: 50)
        var askedCount = 0
        XCTAssertNil(search.bestLogProbability(minimum: -5) { _, _ in
            askedCount += 1
            return unlikely
        })
        XCTAssertEqual(askedCount, 1)
    }

    private func prediction(_ random: inout SeededNumbers) -> ParakeetWordingSearch.Prediction {
        ParakeetWordingSearch.Prediction(
            tokenIDs: [0, 1, 2, 3, blank],
            logProbabilities: (0..<5).map { _ in -Float(random.next(below: 500)) / 100 },
            duration: random.next(below: 3)
        )
    }

    /// Tries every way.
    private func likeliest(
        _ tokens: [Int32],
        _ predictions: [[ParakeetWordingSearch.Prediction]],
        frame: Int,
        writtenCount: Int
    ) -> Float {
        guard writtenCount < tokens.count else { return 0 }
        guard frame < predictions.count else { return -.infinity }
        let prediction = predictions[frame][writtenCount]
        func rest(_ frame: Int, _ writtenCount: Int) -> Float {
            likeliest(tokens, predictions, frame: frame, writtenCount: writtenCount)
        }
        let written = prediction.logProbability(of: tokens[writtenCount])
            + max(rest(frame, writtenCount + 1), rest(frame + prediction.duration, writtenCount + 1))
        let waited = prediction.logProbability(of: blank)
            + max(rest(frame + 1, writtenCount), rest(frame + max(1, prediction.duration), writtenCount))
        return max(written, waited)
    }
}

private struct SeededNumbers {
    private var state: UInt64 = 7

    mutating func next(below limit: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 33) % UInt64(limit))
    }
}
