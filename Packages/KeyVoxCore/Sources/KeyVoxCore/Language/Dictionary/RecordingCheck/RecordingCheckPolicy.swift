import Foundation

/// When the recording lets a dictionary entry replace the words heard. The numbers come from spoken
/// entries heard by both speech engines and from ordinary sentences no entry belongs in.
enum RecordingCheckPolicy {
    /// Each engine has its own scale for how likely a wording is.
    enum Engine: Sendable {
        case whisper
        case parakeet
    }

    /// What each sign adds to the evidence for an entry.
    struct Weights {
        let base: Double
        /// For each unit of log probability the entry fits the recording better than the words heard.
        let difference: Double
        /// Long entries lose more probability than short ones even where they were said.
        let token: Double
        /// For words that are all known, which are more likely meant as they are.
        let knownWords: Double
    }

    /// The least similarity next to words the entry is written with.
    static let minimumSimilarityBesideEntryWords = 0.60
    /// The most entries compared for the same words.
    static let maximumCandidatesPerPlace = 3
    /// The most entries compared for one chunk, apart from the matcher's own changes.
    static let maximumCandidates = 8

    /// The least similarity of words the matcher leaves alone that are still worth a comparison. The
    /// better known they are, the more of them only sound a little like some entry.
    static func minimumSimilarity(of words: [SoundMatchWord]) -> Double {
        if words.allSatisfy({ $0.standing == .everyday }) { return 0.80 }
        return words.allSatisfy(\.isKnown) ? 0.72 : 0.64
    }

    static func weights(for engine: Engine) -> Weights {
        switch engine {
        case .whisper: Weights(base: 1.24, difference: 0.336, token: 1.27, knownWords: -1.41)
        case .parakeet: Weights(base: 2.56, difference: 0.369, token: 0.76, knownWords: -2.44)
        }
    }

    /// The least evidence for a change. The matcher's own changes have proven themselves by their
    /// sound already, so the recording only has to speak against them to refuse them.
    static func minimumEvidence(for origin: RecordingCheckCandidate.Origin) -> Double {
        switch origin {
        case .matcher: 0
        case .recording: 0.5
        }
    }
}
