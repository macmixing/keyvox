import Foundation

/// Finds the spoken passages in a long recording: stretches of sound separated by pauses of at
/// least `minimumPauseSeconds`, measured against the recording's own quiet level.
enum TakeFinder {
    struct Take {
        let startSeconds: Double
        let endSeconds: Double
        var durationSeconds: Double { endSeconds - startSeconds }
    }

    static let windowSeconds = 0.02
    /// A window counts as speech when it is this much louder than the recording's quiet level.
    static let speechAboveQuietDB = 15.0
    /// Pauses shorter than this stay inside a take, so breaths between sentences do not split it.
    static let minimumPauseSeconds = 1.2
    static let minimumTakeSeconds = 1.5

    static func takes(in samples: [Float], sampleRate: Int) -> [Take] {
        let windowLength = max(1, Int(Double(sampleRate) * windowSeconds))
        let windowLevels: [Double] = stride(from: 0, to: samples.count, by: windowLength).map { start in
            AudioLevel(samples[start..<min(start + windowLength, samples.count)]).rmsDBFS
        }
        guard !windowLevels.isEmpty else {
            return []
        }

        // The quietest tenth of the recording is its room tone.
        let quietLevel = windowLevels.sorted()[windowLevels.count / 10]
        let threshold = quietLevel + speechAboveQuietDB
        let pauseWindows = Int(minimumPauseSeconds / windowSeconds)

        var takes: [Take] = []
        var takeStart: Int?
        var lastSpeech = 0
        for (index, level) in windowLevels.enumerated() where level >= threshold {
            if let start = takeStart, index - lastSpeech > pauseWindows {
                takes.append(take(from: start, through: lastSpeech))
                takeStart = index
            } else if takeStart == nil {
                takeStart = index
            }
            lastSpeech = index
        }
        if let start = takeStart {
            takes.append(take(from: start, through: lastSpeech))
        }
        return takes.filter { $0.durationSeconds >= minimumTakeSeconds }
    }

    private static func take(from startWindow: Int, through endWindow: Int) -> Take {
        Take(
            startSeconds: Double(startWindow) * windowSeconds,
            endSeconds: Double(endWindow + 1) * windowSeconds
        )
    }
}
