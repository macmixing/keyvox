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
        var predictions: [Int: ParakeetWordingSearch.Prediction] = [:]

        init(step: DecoderStep) {
            self.step = step
        }
    }

    /// The heard tokens a wording stands in for, and the audio they were written in.
    private struct HeardPart {
        let window: Int
        let steps: Range<Int>
        let frames: Range<Int>
        let root: DecoderNode
        let logProbability: Float
    }

    /// Only some joint models tell how likely tokens are that they do not choose.
    var canCompareWordings: Bool {
        let outputs = jointModel.modelDescription.outputDescriptionsByName
        return outputs[WordingConstants.likeliestTokenIDs] != nil && outputs[WordingConstants.likeliestTokenLogits] != nil
    }

    func fits(of wordings: [ParakeetWording], in handle: ParakeetRecording) async -> [ParakeetWordingFit?] {
        var fits = [ParakeetWordingFit?](repeating: nil, count: wordings.count)
        guard let recording = heldRecording(for: handle) else { return fits }
        var heardParts: [Range<Int>: HeardPart] = [:]
        for (index, wording) in wordings.enumerated() {
            await Task.yield()
            do {
                fits[index] = try fit(of: wording, in: recording, heardParts: &heardParts)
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
        heardParts: inout [Range<Int>: HeardPart]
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

        let heard: HeardPart
        if let known = heardParts[first..<(last + 1)] {
            heard = known
        } else {
            let origin = tokens[first].origin
            guard let part = try heardPart(
                window: origin.window,
                steps: origin.step..<(tokens[last].origin.step + 1),
                in: recording
            ) else { return nil }
            heard = part
            heardParts[first..<(last + 1)] = part
        }

        let window = recording.windows[heard.window]
        let following = window.steps[heard.steps.upperBound...].prefix(WordingConstants.followingTokenCount)
        let logProbability = try bestLogProbability(
            of: pieces + following.map(\.tokenID),
            from: heard.root,
            frames: heard.frames,
            minimum: heard.logProbability + wording.minimumDifference(pieces.count),
            in: recording,
            window: heard.window
        )
        return ParakeetWordingFit(
            difference: logProbability.map { $0 - heard.logProbability },
            tokenCount: pieces.count
        )
    }

    private func heardPart(
        window windowIndex: Int,
        steps: Range<Int>,
        in recording: ParakeetCoreMLRecording
    ) throws -> HeardPart? {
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

        // The decoder went through the heard tokens already.
        let root = DecoderNode(step: firstStep.decoderStep)
        var node = root
        for (step, next) in zip(window.steps[steps.lowerBound...], window.steps[(steps.lowerBound + 1)...].prefix(steps.count + following.count - 1)) {
            let behind = DecoderNode(step: next.decoderStep)
            node.next[step.tokenID] = behind
            node = behind
        }
        return try bestLogProbability(
            of: window.steps[steps].map(\.tokenID) + following.map(\.tokenID),
            from: root,
            frames: frames,
            minimum: WordingConstants.leastHeardLogProbability,
            in: recording,
            window: windowIndex
        ).map {
            HeardPart(window: windowIndex, steps: steps, frames: frames, root: root, logProbability: $0)
        }
    }

    private func bestLogProbability(
        of tokens: [Int32],
        from root: DecoderNode,
        frames: Range<Int>,
        minimum: Float,
        in recording: ParakeetCoreMLRecording,
        window: Int
    ) throws -> Float? {
        var nodes = [root]
        let search = ParakeetWordingSearch(tokens: tokens, blankToken: blankTokenID, frameCount: frames.count)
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
            let frame = frames.lowerBound + frame
            if let known = node.predictions[frame] { return known }
            let prediction = try prediction(
                at: frame,
                of: recording.windows[window].encoderFrames,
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
        let features = try jointModel.prediction(from: MLDictionaryFeatureProvider(dictionary: [
            "encoder_step": MLFeatureValue(multiArray: encoderInput),
            "decoder_step": MLFeatureValue(multiArray: decoderInput),
        ]))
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
