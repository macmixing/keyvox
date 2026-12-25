import Accelerate
@preconcurrency import llama

extension LlamaLoadedModel {
    /// The best token after one token of the last pass, and how far its score is ahead of the next best one.
    func bestToken(row: Int) -> (token: llama_token, lead: Float)? {
        guard let scores = llama_get_logits_ith(context, Int32(row)) else { return nil }
        let count = Int(llama_vocab_n_tokens(vocab))
        var best: Float = 0
        var bestIndex: vDSP_Length = 0
        vDSP_maxvi(scores, 1, &best, &bestIndex, vDSP_Length(count))
        let index = Int(bestIndex)
        var runnerUp = -Float.infinity
        for others in [0..<index, (index + 1)..<count] where !others.isEmpty {
            var highest: Float = 0
            vDSP_maxv(scores + others.lowerBound, 1, &highest, vDSP_Length(others.count))
            runnerUp = max(runnerUp, highest)
        }
        return (llama_token(index), best - runnerUp)
    }
}
