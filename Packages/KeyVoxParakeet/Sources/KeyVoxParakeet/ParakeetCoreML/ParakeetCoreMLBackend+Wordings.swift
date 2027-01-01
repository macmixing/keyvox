#if canImport(CoreML)
import Foundation
import CoreML

extension ParakeetCoreMLBackend {
    private enum WordingConstants {
        /// How many heard tokens behind a wording count too, since they tell whether it ends in the
        /// right place.
        static let followingTokenCount = 2
        /// How many frames behind the last token of the text a wording may still go on for.
        static let trailingFrameCount = 8
        /// The heard words are never further below certain than this. A search that gets there is lost.
        static let leastHeardLogProbability: Float = -30
        static let likeliestTokenIDs = "top_k_ids"
        static let likeliestTokenLogits = "top_k_logits"
    }

    /// The decoder behind some written tokens, and what was already worked out from there.
    private final class DecoderNode {
        let step: DecoderStep
        var next: [Int32: DecoderNode] = [:]
        var predictions: [Int: ParakeetWordingSearch.Prediction]

        init(step: DecoderStep, predictions: [Int: ParakeetWordingSearch.Prediction] = [:]) {
            self.step = step
            self.predictions = predictions
        }
    }

    /// The heard tokens a wording stands in for, and the audio they were written in.
    private struct HeardPart {
        let window: Int
        let frames: Range<Int>
        let root: DecoderNode
        let tokens: [Int32]
        /// Heard tokens behind a wording, which count too.
        let following: [Int32]
        /// How likely the way is that the model took, when it is one the search may take.
        let takenLogProbability: Float?
        /// How likely the likeliest way is, once it is known.
        var bestLogProbability: Float?
    }

    /// What one request works out about the recording, for its wordings to share.
    private struct Comparison {
        var heardParts: [Range<Int>: HeardPart] = [:]
        /// The decoder before each heard token of a window.
        var heardNodes: [Int: [DecoderNode]] = [:]
    }

    static func namesLikeliestTokens(_ jointModel: MLModel) -> Bool {
        let outputs = jointModel.modelDescription.outputDescriptionsByName
        return outputs[WordingConstants.likeliestTokenIDs] != nil && outputs[WordingConstants.likeliestTokenLogits] != nil
    }

    func fits(of wordings: [ParakeetWording], in handle: ParakeetRecording) async -> [ParakeetWordingFit?] {
        var fits = [ParakeetWordingFit?](repeating: nil, count: wordings.count)
        guard let recording = heldRecording(for: handle) else { return fits }
        var comparison = Comparison()
        for (index, wording) in wordings.enumerated() {
            await Task.yield()
            do {
                fits[index] = try fit(of: wording, in: recording, comparison: &comparison)
            } catch {
                return fits
            }
        }
        return fits
    }

    /// Nil when the wording cannot be compared.
    private func fit(
        of wording: ParakeetWording,
        in recording: ParakeetCoreMLRecording,
        comparison: inout Comparison
    ) throws -> ParakeetWordingFit? {
        let range = wording.range
        let tokens = recording.tokens
        guard !range.isEmpty,
              let first = tokens.firstIndex(where: { $0.offset + $0.text.utf8.count > range.lowerBound }),
              let last = tokens.lastIndex(where: { $0.offset < range.upperBound && !$0.text.isEmpty }),
              tokens[first].offset <= range.lowerBound, last >= first,
              tokens[last].offset + tokens[last].text.utf8.count >= range.upperBound,
              tokens[first].origin.window == tokens[last].origin.window else { return nil }

        // Pieces start with the space before a word, and may hold more than the words in question.
        let before = tokens[first].text.utf8.prefix(range.lowerBound - tokens[first].offset)
        let behind = tokens[last].text.utf8.dropFirst(range.upperBound - tokens[last].offset)
        guard let before = String(before), let behind = String(behind),
              let pieces = wordPieces.pieces(of: before + wording.text + behind) else { return nil }

        let heardTokens = first..<(last + 1)
        let origin = tokens[first].origin
        var heard = comparison.heardParts[heardTokens] ?? heardPart(
            window: origin.window,
            steps: origin.step..<(tokens[last].origin.step + 1),
            in: recording,
            comparison: &comparison
        )
        defer { comparison.heardParts[heardTokens] = heard }

        let minimumDifference = wording.minimumDifference(pieces.count)
        let tooUnlikely = ParakeetWordingFit(difference: nil, tokenCount: pieces.count)
        func logProbability(atLeast minimum: Float) throws -> Float? {
            try bestLogProbability(of: pieces + heard.following, in: heard, atLeast: minimum, recording: recording)
        }
        // The likeliest way is no less likely than the one taken, which costs nothing to know. Most
        // wordings already fall behind that.
        var found: Float?
        if heard.bestLogProbability == nil, let taken = heard.takenLogProbability {
            found = try logProbability(atLeast: taken + minimumDifference)
            guard found != nil else { return tooUnlikely }
        }
        if heard.bestLogProbability == nil {
            heard.bestLogProbability = try bestLogProbability(
                of: heard.tokens + heard.following,
                in: heard,
                atLeast: WordingConstants.leastHeardLogProbability,
                recording: recording
            )
        }
        guard let best = heard.bestLogProbability else { return nil }
        if found == nil { found = try logProbability(atLeast: best + minimumDifference) }
        guard let found, found >= best + minimumDifference else { return tooUnlikely }
        return ParakeetWordingFit(difference: found - best, tokenCount: pieces.count)
    }

    private func heardPart(
        window windowIndex: Int,
        steps: Range<Int>,
        in recording: ParakeetCoreMLRecording,
        comparison: inout Comparison
    ) -> HeardPart {
        let window = recording.windows[windowIndex]
        let following = window.steps[steps.upperBound...].prefix(WordingConstants.followingTokenCount)
        let firstStep = window.steps[steps.lowerBound]
        let start = steps.lowerBound == 0
            ? 0
            : min(firstStep.frame, window.steps[steps.lowerBound - 1].frame + window.steps[steps.lowerBound - 1].duration)
        // Up to the token that comes after all of these, or a little behind the last one.
        let end = following.endIndex < window.steps.endIndex
            ? window.steps[following.endIndex].frame + 1
            : window.steps[window.steps.endIndex - 1].frame + window.steps[window.steps.endIndex - 1].duration
                + WordingConstants.trailingFrameCount
        let frames = start..<max(start + 1, min(end, window.encoderFrames.frameCount))
        return HeardPart(
            window: windowIndex,
            frames: frames,
            root: heardNodes(of: windowIndex, in: recording, comparison: &comparison)[steps.lowerBound],
            tokens: window.steps[steps].map(\.tokenID),
            following: following.map(\.tokenID),
            takenLogProbability: takenLogProbability(of: window.steps[steps.lowerBound..<following.endIndex], from: start)
        )
    }

    /// Nil when the decoding loop moved on in a way the search does not know.
    private func takenLogProbability(of steps: ArraySlice<ParakeetCoreMLRecording.Step>, from start: Int) -> Float? {
        var logProbability: Float = 0
        var reachable = [start]
        for step in steps {
            for (frame, prediction) in step.predictions.sorted(by: { $0.key < $1.key }) {
                guard reachable.contains(frame) else { return nil }
                if frame == step.frame {
                    logProbability += prediction.logProbability(of: step.tokenID)
                    reachable = [frame, frame + prediction.duration]
                } else {
                    logProbability += prediction.logProbability(of: blankTokenID)
                    reachable = [frame + 1, frame + max(1, prediction.duration)]
                }
            }
        }
        return logProbability
    }

    /// The decoder went through the heard tokens already.
    private func heardNodes(
        of windowIndex: Int,
        in recording: ParakeetCoreMLRecording,
        comparison: inout Comparison
    ) -> [DecoderNode] {
        if let nodes = comparison.heardNodes[windowIndex] { return nodes }
        let steps = recording.windows[windowIndex].steps
        let nodes = steps.map { DecoderNode(step: $0.decoderStep, predictions: $0.predictions) }
        for (index, next) in nodes.enumerated().dropFirst() { nodes[index - 1].next[steps[index - 1].tokenID] = next }
        comparison.heardNodes[windowIndex] = nodes
        return nodes
    }

    private func bestLogProbability(
        of tokens: [Int32],
        in heard: HeardPart,
        atLeast minimum: Float,
        recording: ParakeetCoreMLRecording
    ) throws -> Float? {
        var nodes = [heard.root]
        let search = ParakeetWordingSearch(tokens: tokens, blankToken: blankTokenID, frameCount: heard.frames.count)
        return try search.bestLogProbability(minimum: minimum) { frame, writtenCount in
            guard !Task.isCancelled, isHeld(recording) else { throw ParakeetError.cancelled }
            while nodes.count <= writtenCount {
                let token = tokens[nodes.count - 1]
                let node = nodes[nodes.count - 1]
                let next = try node.next[token] ?? DecoderNode(step: runDecoder(targetID: token, state: node.step.state))
                node.next[token] = next
                nodes.append(next)
            }
            let node = nodes[writtenCount]
            let frame = heard.frames.lowerBound + frame
            if let known = node.predictions[frame] { return known }
            let prediction = try prediction(
                at: frame,
                of: recording.windows[heard.window].encoderFrames,
                behind: node.step
            )
            node.predictions[frame] = prediction
            return prediction
        }
    }

    private func prediction(
        at frame: Int,
        of encoderFrames: EncoderFrameAccessor,
        behind decoderStep: DecoderStep
    ) throws -> ParakeetWordingSearch.Prediction {
        let encoderInput = try makeFloat32Array(shape: [1, Constants.encoderChannelCount, 1])
        let decoderInput = try makeFloat32Array(shape: [1, Constants.decoderHiddenSize, 1])
        try encoderFrames.copyFrame(at: frame, into: encoderInput, usesCurrentArtifactLayout: usesCurrentArtifactLayout)
        try normalizeDecoderProjection(decoderStep.output, into: decoderInput)
        let decision = try runJointDecision(encoderStep: encoderInput, decoderStep: decoderInput)
        guard let prediction = decision.likeliestTokens else {
            throw ParakeetError.transcriptionFailed(code: -1, message: "missing_likeliest_tokens")
        }
        return prediction
    }

    func likeliestTokens(from features: MLFeatureProvider) throws -> ParakeetWordingSearch.Prediction {
        let ids = try requireMultiArray(named: WordingConstants.likeliestTokenIDs, from: features)
        let logits = try requireMultiArray(named: WordingConstants.likeliestTokenLogits, from: features)
        let duration = try requireMultiArray(named: "duration", from: features)
        let count = min(ids.count, logits.count)
        guard count > 0, ids.shape.count == 4, logits.shape.count == 4 else {
            throw ParakeetError.transcriptionFailed(code: -1, message: "invalid_likeliest_tokens")
        }

        let values = try (0..<count).map {
            try Self.floatValue(in: logits, atLinearIndex: offset(in: logits, indices: [0, 0, 0, $0]))
        }
        let largest = values.max() ?? 0
        let normalizer = largest + log(values.reduce(0) { $0 + exp($1 - largest) })
        return ParakeetWordingSearch.Prediction(
            tokenIDs: (0..<count).map { int32Value(in: ids, at: [0, 0, 0, $0]) },
            logProbabilities: values.map { $0 - normalizer },
            duration: try mappedDuration(for: int32Value(in: duration, at: [0, 0, 0]))
        )
    }

    private func heldRecording(for handle: ParakeetRecording) -> ParakeetCoreMLRecording? {
        lock.withLock { lastRecording?.handle.id == handle.id ? lastRecording : nil }
    }

    private func isHeld(_ recording: ParakeetCoreMLRecording) -> Bool {
        lock.withLock { lastRecording === recording }
    }
}
#endif
