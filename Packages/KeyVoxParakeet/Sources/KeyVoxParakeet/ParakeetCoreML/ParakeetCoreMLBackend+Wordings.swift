#if canImport(CoreML)
import Foundation
import CoreML

extension ParakeetCoreMLBackend {
    private enum WordingConstants {
        /// How many heard tokens behind a wording count too, since they tell whether it ends in the
        /// right place.
        static let followingTokenCount = 1
        /// How many frames behind the last token of the text a wording may still go on for.
        static let trailingFrameCount = 8
        /// In units of log probability.
        static let searchHeadStart: Float = 1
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

    /// A wording in the pieces the model writes it with, in place of some heard steps of a window.
    private struct Work {
        let index: Int
        let range: Range<Int>
        let window: Int
        let heardSteps: Range<Int>
        /// With the heard tokens behind it, which count too.
        let tokens: [Int32]
        let pieceCount: Int
        /// Of the words heard with the token behind them, and of an average token of the words alone.
        let heardLogProbability: Float
        let averageHeardLogProbability: Float
        let minimumLogProbability: Float
        /// What speaks for the wording besides the recording.
        let advantage: Float
        /// How likely the wording still is once the first token that differs is written.
        let promise: Float

        /// How much speaks for the wording altogether, against the words heard.
        func support(_ logProbability: Float) -> Float { logProbability - heardLogProbability + advantage }

        /// The least log probability with that much support.
        func logProbability(support: Float) -> Float { support + heardLogProbability - advantage }

        func fit(logProbability: Float?) -> ParakeetWordingFit {
            ParakeetWordingFit(
                difference: logProbability.map { $0 - heardLogProbability },
                heardLogProbability: averageHeardLogProbability,
                tokenCount: pieceCount
            )
        }
    }

    private struct OutOfSteps: Error {}

    static func namesLikeliestTokens(_ jointModel: MLModel) -> Bool {
        let outputs = jointModel.modelDescription.outputDescriptionsByName
        return outputs[WordingConstants.likeliestTokenIDs] != nil && outputs[WordingConstants.likeliestTokenLogits] != nil
    }

    func fits(
        of wordings: [ParakeetWording],
        in handle: ParakeetRecording,
        maximumStepCount: Int
    ) async -> [ParakeetWordingFit?] {
        var fits = [ParakeetWordingFit?](repeating: nil, count: wordings.count)
        guard let recording = heldRecording(for: handle) else { return fits }

        var open: [Work] = []
        for (index, wording) in wordings.enumerated() {
            guard let work = work(for: wording, at: index, in: recording) else { continue }
            // What the model said during the transcription already rules most wordings out.
            if work.promise >= work.minimumLogProbability {
                if work.promise - work.minimumLogProbability >= wording.minimumLead { open.append(work) }
            } else {
                fits[index] = work.fit(logProbability: nil)
            }
        }
        var heardNodes: [Int: [DecoderNode]] = [:]
        var remainingStepCount = maximumStepCount
        var likely: [(range: Range<Int>, support: Float)] = []
        for work in open.sorted(by: { $0.support($0.promise) > $1.support($1.promise) }) {
            // Of wordings for some of the same words, only the one with the most support matters.
            let rivalSupport = likely.filter { $0.range.overlaps(work.range) }.map(\.support).max()
            let rivalLogProbability = rivalSupport.map(work.logProbability(support:)) ?? -.infinity
            guard work.promise >= rivalLogProbability else { continue }
            await Task.yield()
            let nodes = heardNodes[work.window] ?? self.heardNodes(of: recording.windows[work.window])
            heardNodes[work.window] = nodes
            do {
                let logProbability = try logProbability(
                    of: work,
                    minimum: max(work.minimumLogProbability, rivalLogProbability),
                    behind: nodes[work.heardSteps.lowerBound],
                    in: recording,
                    remainingStepCount: &remainingStepCount
                )
                guard logProbability != nil || rivalLogProbability <= work.minimumLogProbability else { continue }
                fits[work.index] = work.fit(logProbability: logProbability)
                logProbability.map { likely.append((work.range, work.support($0))) }
            } catch {
                return fits
            }
        }
        return fits
    }

    /// Nil when the wording cannot be compared.
    private func work(for wording: ParakeetWording, at index: Int, in recording: ParakeetCoreMLRecording) -> Work? {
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

        let window = recording.windows[tokens[first].origin.window]
        let heardSteps = tokens[first].origin.step..<(tokens[last].origin.step + 1)
        let following = window.steps[heardSteps.upperBound...].prefix(WordingConstants.followingTokenCount)
        let counted = heardSteps.lowerBound..<following.endIndex
        let wordingTokens = pieces + following.map(\.tokenID)
        let logProbabilities = window.steps[counted].map { $0.logProbability(blankToken: blankTokenID) }
        let heardLogProbability = logProbabilities.reduce(0, +)
        return Work(
            index: index,
            range: range,
            window: tokens[first].origin.window,
            heardSteps: heardSteps,
            tokens: wordingTokens,
            pieceCount: pieces.count,
            heardLogProbability: heardLogProbability,
            averageHeardLogProbability: logProbabilities.prefix(heardSteps.count).reduce(0, +) / Float(heardSteps.count),
            minimumLogProbability: heardLogProbability + wording.minimumDifference(pieces.count),
            advantage: wording.advantage(pieces.count),
            promise: promise(of: wordingTokens, inPlaceOf: window.steps[counted])
        )
    }

    /// The likeliest the first token that differs was where the model went, behind those before it.
    private func promise(of tokens: [Int32], inPlaceOf steps: ArraySlice<ParakeetCoreMLRecording.Step>) -> Float {
        var logProbability: Float = 0
        for (token, step) in zip(tokens, steps) {
            guard token == step.tokenID else {
                return logProbability + step.likeliestLogProbability(of: token, blankToken: blankTokenID)
            }
            logProbability += step.logProbability(blankToken: blankTokenID)
        }
        return logProbability
    }

    /// The decoder went through the heard tokens already.
    private func heardNodes(of window: ParakeetCoreMLRecording.Window) -> [DecoderNode] {
        let nodes = window.steps.map { step in
            DecoderNode(step: step.decoderStep, predictions: Dictionary(
                step.predictions.map { ($0.frame, $0.prediction) },
                uniquingKeysWith: { first, _ in first }
            ))
        }
        for (index, next) in nodes.enumerated().dropFirst() { nodes[index - 1].next[window.steps[index - 1].tokenID] = next }
        return nodes
    }

    /// Nil when the wording falls behind what it needs. Throws when no steps are left for it.
    private func logProbability(
        of work: Work,
        minimum: Float,
        behind root: DecoderNode,
        in recording: ParakeetCoreMLRecording,
        remainingStepCount: inout Int
    ) throws -> Float? {
        let window = recording.windows[work.window]
        let frames = frames(of: work, in: window)
        var nodes = [root]
        let search = ParakeetWordingSearch(
            tokens: work.tokens,
            blankToken: blankTokenID,
            frameCount: frames.count,
            headStart: WordingConstants.searchHeadStart
        )
        func takeStep() throws {
            guard !Task.isCancelled, isHeld(recording) else { throw ParakeetError.cancelled }
            guard remainingStepCount > 0 else { throw OutOfSteps() }
            remainingStepCount -= 1
        }
        return try search.bestLogProbability(minimum: minimum) { frame, writtenCount in
            while nodes.count <= writtenCount {
                let token = work.tokens[nodes.count - 1]
                let node = nodes[nodes.count - 1]
                if node.next[token] == nil {
                    try takeStep()
                    node.next[token] = DecoderNode(step: try runDecoder(targetID: token, state: node.step.state))
                }
                nodes.append(node.next[token]!)
            }
            let node = nodes[writtenCount]
            let frame = frames.lowerBound + frame
            if let known = node.predictions[frame] { return known }
            try takeStep()
            let prediction = try prediction(at: frame, of: window.encoderFrames, behind: node.step)
            node.predictions[frame] = prediction
            return prediction
        }
    }

    /// The audio a wording may be written in: from behind the token before it up to the token that
    /// comes after all of its own, or a little behind the last one.
    private func frames(of work: Work, in window: ParakeetCoreMLRecording.Window) -> Range<Int> {
        let steps = window.steps
        let first = work.heardSteps.lowerBound
        let start = first == 0 ? 0 : min(steps[first].frame, steps[first - 1].frame + steps[first - 1].duration)
        let next = work.heardSteps.upperBound + work.tokens.count - work.pieceCount
        let end = next < steps.count
            ? steps[next].frame + 1
            : steps[steps.count - 1].frame + steps[steps.count - 1].duration + WordingConstants.trailingFrameCount
        return start..<max(start + 1, min(end, window.encoderFrames.frameCount))
    }

    private func prediction(
        at frame: Int,
        of encoderFrames: EncoderFrameAccessor,
        behind decoderStep: DecoderStep
    ) throws -> ParakeetWordingSearch.Prediction {
        let encoderInput = try makeFloat32Array(shape: [1, Constants.encoderChannelCount, 1])
        try encoderFrames.copyFrame(at: frame, into: encoderInput, usesCurrentArtifactLayout: usesCurrentArtifactLayout)
        let decision = try runJointDecision(
            encoderStep: encoderInput,
            decoderStep: decoderStep.projection,
            namesLikeliestTokens: true
        )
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
        guard count > 0, ids.dataType == .int32,
              let idStride = ids.strides.last?.intValue, let logitStride = logits.strides.last?.intValue,
              ids.shape.last?.intValue == ids.count, logits.shape.last?.intValue == logits.count else {
            throw ParakeetError.transcriptionFailed(code: -1, message: "invalid_likeliest_tokens")
        }

        // Read in one go, since this runs at every step of a transcription.
        let idValues = ids.dataPointer.assumingMemoryBound(to: Int32.self)
        let logitValues: [Float]
        switch logits.dataType {
        case .float32:
            let values = logits.dataPointer.assumingMemoryBound(to: Float.self)
            logitValues = (0..<count).map { values[$0 * logitStride] }
        case .float16:
            let values = logits.dataPointer.assumingMemoryBound(to: UInt16.self)
            logitValues = (0..<count).map { ParakeetFloat16Storage.float(from: values[$0 * logitStride]) }
        default:
            throw ParakeetError.transcriptionFailed(code: -1, message: "unsupported_float_array_data_type")
        }
        return ParakeetWordingSearch.Prediction(
            tokenIDs: (0..<count).map { idValues[$0 * idStride] },
            logits: logitValues,
            duration: try mappedDuration(for: int32Value(in: duration, at: [0, 0, 0]))
        )
    }

    private func heldRecording(for handle: ParakeetRecording) -> ParakeetCoreMLRecording? {
        lock.withLock { lastRecording.flatMap { $0 === handle.contents ? $0 : nil } }
    }

    private func isHeld(_ recording: ParakeetCoreMLRecording) -> Bool {
        lock.withLock { lastRecording === recording }
    }
}
#endif
