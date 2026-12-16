import Foundation

/// Class probabilities of an output layer on the frozen encoder.
struct HeadScores {
    let math: EncoderMath
    let observe: (([Float], [Float]) -> Void)?

    /// Class zero means leave the text as it is.
    func probabilities(_ head: ResidualHead, word: [Float], beside: [Float] = []) -> [Float] {
        var logits = product(head.base, word + [1])
        var hidden = product(head.up, word + beside + [1])
        for i in hidden.indices {
            hidden[i] = hidden[i] / (1 + expf(-hidden[i]))
        }
        for (i, correction) in product(head.down, hidden).enumerated() {
            logits[i] += correction
        }
        var probabilities = logits
        EncoderMath.softmax(&probabilities, probabilities.count)
        observe?(logits, probabilities)
        return probabilities
    }

    private func product(_ layer: LinearWeight, _ features: [Float]) -> [Float] {
        var result = [Float](repeating: 0, count: layer.rows)
        math.linear(layer, features, &result, 1)
        return result
    }
}
