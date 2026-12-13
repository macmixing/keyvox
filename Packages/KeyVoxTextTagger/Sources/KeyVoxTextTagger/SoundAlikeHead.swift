import Foundation
import KeyVoxCore

struct SoundAlikeHead {
    struct Proposal {
        let range: Range<Int>
        let replacement: String
        let confidence: Float
    }

    let scores: HeadScores
    let tokenizer: SentencePieceTokenizer

    func proposal(_ range: Range<Int>, heard: String, choices: [String], threshold: Float) -> Proposal? {
        let math = scores.math, weights = math.weights
        let query = scores.project(weights.sound, range)
        let embedding = math.half(weights.tokens)
        let size = weights.embedding

        func similarity(_ phrase: String) -> Float {
            var sequence = [Float](repeating: 0, count: size)
            var word = sequence
            // Reset the inner recurrence at each word boundary.
            for part in phrase.split(separator: " ") {
                let tokens = tokenizer.encode(String(part), words: []).ids
                for (index, id) in tokens.enumerated() {
                    for j in 0..<size {
                        word[j] = (index == 0 ? 0 : word[j]*0.5) + Float(embedding[id*size+j])
                    }
                }
                for j in 0..<size { sequence[j] = sequence[j]*0.75 + word[j] }
            }
            var dot: Float = 0
            for j in 0..<size { dot += sequence[j] * query[j] }
            return dot / sqrtf(Float(size))
        }

        let keep = similarity(heard) + Float(math.half(weights.margin).pointee)
        let probabilities = scores.probabilities([keep] + choices.map(similarity))
        guard let winner = probabilities.uniqueWinner(above: threshold) else { return nil }
        return Proposal(range: range, replacement: choices[winner-1], confidence: probabilities[winner])
    }

    static func resolve(_ proposals: [Proposal]) -> [Proposal] {
        let ranked = proposals.sorted { $0.confidence > $1.confidence }
        var accepted = [Proposal]()
        var occupied = IndexSet()
        var start = 0
        while start < ranked.count {
            var end = start+1
            while end < ranked.count && ranked[end].confidence == ranked[start].confidence { end += 1 }
            let group = ranked[start..<end].filter { !occupied.intersects(integersIn: $0.range) }
            var seen = IndexSet(), ties = IndexSet()
            for item in group {
                ties.formUnion(seen.intersection(IndexSet(integersIn: item.range)))
                seen.insert(integersIn: item.range)
            }
            for item in group where !ties.intersects(integersIn: item.range) {
                accepted.append(item)
                occupied.insert(integersIn: item.range)
            }
            start = end
        }
        return accepted
    }
}
