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
    /// Whether the lexicon has all the words heard.
    let isKnown: Bool

    func overlaps(_ other: RecordingCheckCandidate) -> Bool {
        NSIntersectionRange(range, other.range).length > 0
    }

    func moved(to range: NSRange) -> RecordingCheckCandidate {
        RecordingCheckCandidate(origin: origin, range: range, replacement: replacement, isKnown: isKnown)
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

    /// The least difference that is still enough evidence.
    func minimumDifference(tokenCount: Int, weights: RecordingCheckPolicy.Weights) -> Float {
        let missing = RecordingCheckPolicy.minimumEvidence(for: origin)
            - evidenceWithoutRecording(tokenCount: tokenCount, weights: weights)
        return Float(missing / weights.difference)
    }

    private func evidenceWithoutRecording(tokenCount: Int, weights: RecordingCheckPolicy.Weights) -> Double {
        weights.base
            + weights.token * Double(tokenCount)
            + (isKnown ? weights.knownWords : 0)
    }
}
