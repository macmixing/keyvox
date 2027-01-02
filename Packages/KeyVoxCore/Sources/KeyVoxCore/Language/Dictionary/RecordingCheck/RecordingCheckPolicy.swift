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
    }

    /// How much less likely than a single known word an entry may be, in log probability, however long it
    /// is. Such a word is often a name of its own that only sounds like the entry.
    static let minimumDifferenceOfKnownWord: Float = -4

    /// How much less likely than the words heard an entry the matcher left out may be, in log probability,
    /// however long it is. What the engine wrote is nearer to what was said than an entry it finds that unlikely.
    static func minimumDifferenceOfAddition(for engine: Engine) -> Float {
        switch engine {
        case .whisper: -14
        case .parakeet: -10
        }
    }

    /// An entry with at least this share of other consonants than the words, and less like them than
    /// `closeSimilarity`, is mostly another word that only shares much of its sound.
    static let minimumShareOfOtherConsonants = 0.16
    static let closeSimilarity = 0.92

    /// How much less likely than the words heard such an entry may be, in log probability, however long it
    /// is. What an engine writes for a word it does not know keeps its consonants more often than its vowels.
    static func minimumDifferenceWithOtherConsonants(for engine: Engine) -> Float {
        switch engine {
        case .whisper: -10
        case .parakeet: -6
        }
    }

    /// The least similarity next to words the entry is written with.
    static let minimumSimilarityBesideEntryWords = 0.60
    /// The most entries compared for the same words.
    static let maximumCandidatesPerPlace = 3
    /// The most entries compared for one chunk, apart from the matcher's own changes.
    static let maximumCandidates = 8

    /// The most steps of the engine for one chunk, as a share of what its transcription took. It keeps
    /// the check short beside the transcription on every device, whatever the size of the dictionary.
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

    static func weights(for engine: Engine) -> Weights {
        switch engine {
        case .whisper: Weights(base: -0.58, difference: 0.293, token: 1.11, knownWords: -1.29, spelling: 2.69)
        case .parakeet: Weights(base: -0.11, difference: 0.289, token: 0.66, knownWords: -1.60, spelling: 2.58)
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
