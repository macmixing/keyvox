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
        /// For an entry spelled like the words, which the engine is more likely to have misheard.
        let spelling: Double
        /// For a single word. An engine writes what it does not know in pieces more often than as another word.
        let singleWord: Double
        /// For a single word with a capital, which is often a name of its own that only sounds like the entry.
        let singleName: Double
        /// For names that engines know or many people have, which they hardly mistake.
        let ownName: Double
    }

    /// How much less likely than the words heard an entry the matcher left out may be, in log probability,
    /// however long it is. What the engine wrote is nearer to what was said than an entry it finds that unlikely.
    static func minimumDifference(for engine: Engine) -> Float {
        switch engine {
        case .whisper: -8
        case .parakeet: -6
        }
    }

    /// The same where the words make up a long word that only shares much of its sound with the entry, or lacks
    /// some of it. Engines write long words they do not know in many ways, so it may still be the entry.
    static let minimumDifferenceOfAnotherLongWord: Float = -5
    /// The same in place of a single word the engine was sure of, such as a name it wrote right.
    static let minimumDifferenceFromSureWord: Float = -3
    /// How likely the engine found each token of such a word at least, in log probability.
    static let leastLogProbabilityOfSureWord: Float = -0.5

    /// The least similarity next to words the entry is written with.
    static let minimumSimilarityBesideEntryWords = 0.60
    /// The most entries compared for the same words.
    static let maximumCandidatesPerPlace = 3
    /// The most entries compared for one chunk, apart from the matcher's own changes.
    static let maximumCandidates = 8

    /// The most steps of the engine for one chunk, as a share of what its transcription took, so that
    /// comparing stays short beside it on every device. Finding the candidates takes longer the larger the
    /// dictionary is.
    static func maximumStepCount(transcriptionStepCount: Int, engine: Engine) -> Int {
        let stepCount = transcriptionStepCount + encoderStepCount(of: engine)
        return Int((maximumStepShare(of: engine) * Double(stepCount)).rounded(.up))
    }

    /// Parakeet takes several steps for each token of an entry, so less would rarely finish one.
    private static func maximumStepShare(of engine: Engine) -> Double {
        switch engine {
        case .whisper: 0.13
        case .parakeet: 0.25
        }
    }

    /// How many steps take as long as listening to a chunk before the first one.
    private static func encoderStepCount(of engine: Engine) -> Int {
        switch engine {
        case .whisper: 20
        case .parakeet: 80
        }
    }

    /// How promising an entry must be for the engine to run again for it, in log probability above the
    /// least that is enough. The matcher's own changes are wrong more often, so each one is checked.
    static func minimumLead(for origin: RecordingCheckCandidate.Origin, engine: Engine) -> Float {
        switch (origin, engine) {
        case (.matcher, _): 0
        case (.recording, .whisper): 2
        case (.recording, .parakeet): 1
        }
    }

    /// The least similarity of words the matcher leaves alone that are still worth a comparison. The
    /// better known they are, the more of them only sound a little like some entry.
    static func minimumSimilarity(of words: [SoundMatchWord]) -> Double {
        if words.allSatisfy({ $0.standing == .everyday }) { return 0.84 }
        return words.allSatisfy(\.isKnown) ? 0.72 : 0.64
    }

    /// Evidence above zero is enough for an entry. The matcher's own changes have proven themselves by their
    /// sound already, so other signs count for them than for what it left out.
    static func weights(for origin: RecordingCheckCandidate.Origin, engine: Engine) -> Weights {
        switch (origin, engine) {
        case (.recording, .whisper):
            Weights(
                base: 1.33, difference: 0.55, token: 1.44, knownWords: -0.41, spelling: 0.48,
                singleWord: -1.80, singleName: -1.19, ownName: -0.78
            )
        case (.matcher, .whisper):
            Weights(
                base: -2.12, difference: 0.29, token: 1.70, knownWords: -1.10, spelling: 4.39,
                singleWord: -0.62, singleName: -2.49, ownName: -0.78
            )
        case (.recording, .parakeet):
            Weights(
                base: 0.54, difference: 0.47, token: 0.96, knownWords: -0.41, spelling: 0,
                singleWord: -1.24, singleName: -0.42, ownName: -1.36
            )
        case (.matcher, .parakeet):
            Weights(
                base: 0.44, difference: 0.30, token: 0.89, knownWords: -0.85, spelling: 0,
                singleWord: 0, singleName: -1.03, ownName: -1.09
            )
        }
    }
}
