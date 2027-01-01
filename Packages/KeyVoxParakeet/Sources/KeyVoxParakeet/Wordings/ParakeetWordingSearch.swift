import Foundation

/// Finds the likeliest way the model could have written some tokens within some audio frames.
///
/// At every frame the model either writes the next token or moves on. The search always carries on
/// from the most promising point reached so far, so it asks the model about few of them.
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

        init(tokenIDs: [Int32], logits: [Float], duration: Int) {
            let largest = logits.max() ?? 0
            let sum = logits.reduce(0.0) { $0 + exp(Double($1 - largest)) }
            let normalizer = largest + Float(log(sum))
            self.init(tokenIDs: tokenIDs, logProbabilities: logits.map { $0 - normalizer }, duration: duration)
        }
    }

    let tokens: [Int32]
    let blankToken: Int32
    let frameCount: Int
    /// What each written token is worth when the search chooses where to carry on. It makes the search
    /// finish a wording that fits before trying every other way, which takes far fewer predictions and
    /// may miss a way that is a little likelier.
    var headStart: Float = 0

    /// Nil when no way reaches `minimum`. `predict` is asked for a frame and the number of tokens before it.
    func bestLogProbability(
        minimum: Float,
        predict: (_ frame: Int, _ writtenCount: Int) throws -> Prediction
    ) rethrows -> Float? {
        let width = tokens.count + 1
        var best = [Float](repeating: -.infinity, count: (frameCount + 1) * width)
        var isSettled = [Bool](repeating: false, count: best.count)
        best[0] = 0
        func priority(_ point: Int) -> Float { best[point] + headStart * Float(point % width) }
        while true {
            var next: Int?
            for point in best.indices
            where !isSettled[point] && best[point] >= minimum && priority(point) > (next.map(priority) ?? -.infinity) {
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
