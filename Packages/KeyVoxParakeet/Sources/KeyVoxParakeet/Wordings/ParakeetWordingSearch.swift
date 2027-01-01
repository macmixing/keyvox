/// Finds the likeliest way the model could have written some tokens within some audio frames.
///
/// At every frame the model either writes the next token or moves on. The search always carries on
/// from the likeliest point reached so far, so it asks the model about few of them.
struct ParakeetWordingSearch {
    /// What the model says at one frame behind the tokens written so far.
    struct Prediction {
        let tokenIDs: [Int32]
        let logProbabilities: [Float]
        /// How many frames the model moves on by.
        let duration: Int

        /// The model only names its likeliest tokens. Any other is less likely than all of those.
        func logProbability(of token: Int32) -> Float {
            tokenIDs.firstIndex(of: token).map { logProbabilities[$0] }
                ?? (logProbabilities.min() ?? 0) - unnamedTokenDistance
        }

        private let unnamedTokenDistance: Float = 1

        init(tokenIDs: [Int32], logProbabilities: [Float], duration: Int) {
            self.tokenIDs = tokenIDs
            self.logProbabilities = logProbabilities
            self.duration = duration
        }
    }

    let tokens: [Int32]
    let blankToken: Int32
    let frameCount: Int

    /// Nil when no way reaches `minimum`. `predict` is asked for a frame and the number of tokens before it.
    func bestLogProbability(
        minimum: Float,
        predict: (_ frame: Int, _ writtenCount: Int) throws -> Prediction
    ) rethrows -> Float? {
        let width = tokens.count + 1
        var best = [Float](repeating: -.infinity, count: (frameCount + 1) * width)
        var isSettled = [Bool](repeating: false, count: best.count)
        best[0] = 0
        while true {
            var next: Int?
            for point in best.indices
            where !isSettled[point] && best[point] >= minimum && best[point] > (next.map { best[$0] } ?? -.infinity) {
                next = point
            }
            guard let point = next else { return nil }
            let (frame, writtenCount) = point.quotientAndRemainder(dividingBy: width)
            if writtenCount == tokens.count { return best[point] }
            isSettled[point] = true
            guard frame < frameCount else { continue }

            let prediction = try predict(frame, writtenCount)
            let written = best[point] + prediction.logProbability(of: tokens[writtenCount])
            let waited = best[point] + prediction.logProbability(of: blankToken)
            func reach(_ frame: Int, _ writtenCount: Int, _ logProbability: Float) {
                let point = min(frameCount, frame) * width + writtenCount
                best[point] = max(best[point], logProbability)
            }
            reach(frame, writtenCount + 1, written)
            reach(frame + prediction.duration, writtenCount + 1, written)
            reach(frame + 1, writtenCount, waited)
            reach(frame + max(1, prediction.duration), writtenCount, waited)
        }
    }
}
