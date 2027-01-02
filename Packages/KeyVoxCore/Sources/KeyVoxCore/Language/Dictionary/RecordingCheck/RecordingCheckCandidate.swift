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
    /// Whether the entry has other consonants than the words, so that it is mostly another word.
    let hasOtherConsonants: Bool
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

    /// How much speaks for the entry.
    func evidence(difference: Float, tokenCount: Int, weights: RecordingCheckPolicy.Weights) -> Double {
        evidenceWithoutRecording(tokenCount: tokenCount, weights: weights) + weights.difference * Double(difference)
    }

    /// Whether the recording can refuse the matcher's own change. Words nobody knows are a misspelling
    /// either way, so they stay only where the entry is another word too.
    var isRefusable: Bool { origin == .matcher && (isKnown || hasOtherConsonants) }

    /// The least difference that is still enough evidence.
    func minimumDifference(tokenCount: Int, engine: RecordingCheckPolicy.Engine) -> Float {
        let weights = RecordingCheckPolicy.weights(for: engine)
        let missing = RecordingCheckPolicy.minimumEvidence(for: origin)
            - evidenceWithoutRecording(tokenCount: tokenCount, weights: weights)
        var difference = Float(missing / weights.difference)
        if origin == .recording {
            difference = max(difference, RecordingCheckPolicy.minimumDifferenceOfAddition(for: engine))
            if isKnown, isOneWord { difference = max(difference, RecordingCheckPolicy.minimumDifferenceOfKnownWord) }
        }
        if hasOtherConsonants {
            difference = max(difference, RecordingCheckPolicy.minimumDifferenceWithOtherConsonants(for: engine))
        }
        return difference
    }

    private func evidenceWithoutRecording(tokenCount: Int, weights: RecordingCheckPolicy.Weights) -> Double {
        weights.base
            + weights.token * Double(tokenCount)
            + (isKnown ? weights.knownWords : 0)
            + weights.spelling * spellingSimilarity
    }
}
