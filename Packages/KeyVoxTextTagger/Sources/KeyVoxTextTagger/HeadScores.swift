import Foundation

extension Array where Element == Float {
    /// Class zero always means keep.
    func uniqueWinner(above threshold: Float) -> Int? {
        guard let best = self.max(), best > threshold,
              let index = firstIndex(of: best), index > 0, lastIndex(of: best) == index else { return nil }
        return index
    }
}

struct HeadScores {
    let math: EncoderMath
    let pooled: [Float]
    let firstWord: Int
    let observe: (([Float], [Float]) -> Void)?

    func project(_ layer: LinearWeight, _ words: Range<Int>) -> [Float] {
        let d = math.weights.width
        let profile = math.half(math.weights.profile)
        var features = [Float](repeating: 0, count: layer.columns)
        for word in words {
            let offset = (word-firstWord)*d
            for j in 0..<d { features[j] = features[j]*0.5 + pooled[offset+j] }
        }
        for j in 0..<math.weights.profileSize { features[d+j] = Float(profile[j]) }
        var output = [Float](repeating: 0, count: layer.rows)
        math.linear(layer, features, &output, 1)
        return output
    }

    func probabilities(_ logits: [Float]) -> [Float] {
        var result = logits
        EncoderMath.softmax(&result, logits.count)
        observe?(logits, result)
        return result
    }
}
