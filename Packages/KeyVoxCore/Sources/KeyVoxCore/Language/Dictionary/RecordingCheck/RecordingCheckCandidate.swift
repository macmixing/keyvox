import Foundation

/// An entry that may have been said where other words were heard.
struct RecordingCheckCandidate: Sendable {
    enum Origin: Sendable {
        /// The matcher changes these words without the recording.
        case matcher
        /// Only the recording can tell.
        case recording
    }

    let origin: Origin
    let range: NSRange
    let replacement: String
    /// Whether the lexicon knows all the words heard. One it only lists counts unless it is written as a name.
    let isKnown: Bool
    /// Whether a single word was heard.
    let isOneWord: Bool
    /// Whether the words have the capital of a name.
    let isCapitalized: Bool
    /// Whether all of them are names that engines know or many people have.
    let isOwnName: Bool
    /// Whether the entry sounds exactly like the words.
    let hasSameSound: Bool
    /// How much the entry is spelled like the words, from 1 for the same letters down.
    let spellingSimilarity: Double

    func overlaps(_ other: RecordingCheckCandidate) -> Bool {
        NSIntersectionRange(range, other.range).length > 0
    }

    /// The entry as an engine writes it there, which starts a sentence with a capital.
    func spoken(inPlaceOf heard: String) -> String {
        guard heard.first?.isUppercase == true, let first = replacement.first, first.isLowercase else {
            return replacement
        }
        return first.uppercased() + replacement.dropFirst()
    }

    /// Whether the recording can refuse the matcher's own change. An entry that sounds exactly like words nobody
    /// knows is how these are written.
    var isRefusable: Bool { origin == .matcher && (isKnown || !hasSameSound) }

    /// How much speaks for the entry. Anything above zero is enough.
    func evidence(difference: Float, tokenCount: Int, engine: RecordingCheckPolicy.Engine) -> Double {
        let weights = RecordingCheckPolicy.weights(for: origin, engine: engine)
        return evidenceWithoutRecording(tokenCount: tokenCount, weights: weights) + weights.difference * Double(difference)
    }

    /// What speaks for the entry besides the recording, in log probability. It makes up for as much difference.
    func advantage(tokenCount: Int, engine: RecordingCheckPolicy.Engine) -> Float {
        let weights = RecordingCheckPolicy.weights(for: origin, engine: engine)
        return Float(evidenceWithoutRecording(tokenCount: tokenCount, weights: weights) / weights.difference)
    }

    /// The least difference that is still enough evidence, and not beyond the limits.
    func minimumDifference(tokenCount: Int, engine: RecordingCheckPolicy.Engine) -> Float {
        let difference = -advantage(tokenCount: tokenCount, engine: engine)
        switch origin {
        case .matcher: return hasSameSound ? RecordingCheckPolicy.minimumDifferenceOfSameSound : difference
        case .recording: return max(difference, RecordingCheckPolicy.minimumDifference(for: engine))
        }
    }

    private func evidenceWithoutRecording(tokenCount: Int, weights: RecordingCheckPolicy.Weights) -> Double {
        weights.base
            + weights.token * Double(tokenCount)
            + (isKnown ? weights.knownWords : 0)
            + weights.spelling * spellingSimilarity
            + (isOneWord ? weights.singleWord : 0)
            + (isOneWord && isCapitalized ? weights.singleName : 0)
            + (isOwnName ? weights.ownName : 0)
    }
}
