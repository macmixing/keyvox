import Foundation

enum TTSPlaybackCoordinatorBufferingPolicy {
    static let singleChunkStartBufferedSeconds: Double = 0.30
    static let multiChunkMinimumRunwaySeconds: Double = 0.60
    static let backgroundContinuationSingleChunkStartBufferedSeconds: Double = 0.45
    static let backgroundContinuationMultiChunkMinimumRunwaySeconds: Double = 1.2
    static let singleChunkMinimumCoverageSeconds: Double = 1.8
    static let multiChunkMinimumCoverageSeconds: Double = 1.35
    static let longFormMinimumCoverageSeconds: Double = 2.4
    static let ultraLongFormMinimumCoverageSeconds: Double = 3.2
    static let longFormStartupLeadRatio: Double = 0.28
    static let ultraLongFormStartupLeadRatio: Double = 0.34
    static let conservativeForegroundRealtimeFactor: Double = 0.88
    static let longFormForegroundRealtimeFactor: Double = 0.62
    static let ultraLongFormForegroundRealtimeFactor: Double = 0.56
    static let returnToHostRunwaySeconds: Double = 6.0
    static let conservativeBackgroundRealtimeFactor: Double = 0.58
    static let remainingWorkSafetyMarginSeconds: Double = 2.5
    static let foregroundRemainingWorkSafetyMarginSeconds: Double = 0.35
    static let minimumLeadRatio: Double = 0.10
    static let backgroundSafetyReleaseRatio: Double = 0.92
    static let longFormChunkThreshold = 24
    static let ultraLongFormChunkThreshold = 64
    static let longFormBackgroundRealtimeFactor: Double = 0.52
    static let ultraLongFormBackgroundRealtimeFactor: Double = 0.42

    /// The buffer playback starts on.
    static func requiredStartSampleCount(sampleRate: Double, chunkCount: Int) -> Int {
        let seconds = chunkCount == 1
            ? singleChunkStartBufferedSeconds
            : multiChunkMinimumRunwaySeconds
        return Int(sampleRate * seconds)
    }

    /// The start buffer the background continuation runway never drops below.
    static func backgroundContinuationRequiredStartSampleCount(sampleRate: Double, chunkCount: Int) -> Int {
        let seconds = chunkCount == 1
            ? backgroundContinuationSingleChunkStartBufferedSeconds
            : backgroundContinuationMultiChunkMinimumRunwaySeconds
        return Int(sampleRate * seconds)
    }

    /// The buffer that covers the start buffer, the coverage floor, and the time the remaining
    /// audio takes beyond playback at the given realtime factor, never more than the remaining audio.
    static func runwayBufferedSampleCount(
        sampleRate: Double,
        remainingEstimatedSamples: Int,
        requiredStartSamples: Int,
        minimumCoverageSeconds: Double,
        realtimeFactor: Double,
        remainingWorkSafetyMarginSeconds: Double
    ) -> Int {
        let minimumCoverageSamples = Int(sampleRate * minimumCoverageSeconds)
        if remainingEstimatedSamples <= minimumCoverageSamples {
            return max(requiredStartSamples, remainingEstimatedSamples)
        }

        let deficitFactor = max(0, (1.0 / realtimeFactor) - 1.0)
        let remainingEstimatedSeconds = Double(remainingEstimatedSamples) / sampleRate
        let uncappedRequiredDeficitSeconds = (remainingEstimatedSeconds * deficitFactor)
            + remainingWorkSafetyMarginSeconds
        let requiredDeficitSeconds = min(remainingEstimatedSeconds, uncappedRequiredDeficitSeconds)
        let deterministicRunwaySamples = Int(requiredDeficitSeconds * sampleRate)

        return max(
            requiredStartSamples,
            minimumCoverageSamples,
            deterministicRunwaySamples
        )
    }

    static func leadProtectedBufferedSampleCount(
        remainingEstimatedSamples: Int,
        realtimeFactor: Double,
        minimumLeadRatio: Double
    ) -> Int {
        guard remainingEstimatedSamples > 0 else { return 0 }
        let leadProtectionFactor = max(
            0,
            (1.0 - realtimeFactor) + (minimumLeadRatio / max(0.0001, 1.0 - minimumLeadRatio))
        )
        return Int(ceil(Double(remainingEstimatedSamples) * leadProtectionFactor))
    }

    static func isBackgroundSafe(
        queuedSampleCount: Int,
        requiredSampleCount: Int,
        wasSafe: Bool
    ) -> Bool {
        guard requiredSampleCount > 0 else { return false }

        if wasSafe {
            let releaseThreshold = Int(
                ceil(Double(requiredSampleCount) * backgroundSafetyReleaseRatio)
            )
            return queuedSampleCount >= releaseThreshold
        }

        return queuedSampleCount >= requiredSampleCount
    }

    static func startupBufferedSampleCount(
        sampleRate: Double,
        chunkCount: Int,
        remainingEstimatedSamples: Int
    ) -> Int {
        let requiredStartSamples = requiredStartSampleCount(
            sampleRate: sampleRate,
            chunkCount: chunkCount
        )

        guard chunkCount > longFormChunkThreshold else {
            let deterministicRunwaySamples = runwayBufferedSampleCount(
                sampleRate: sampleRate,
                remainingEstimatedSamples: remainingEstimatedSamples,
                requiredStartSamples: requiredStartSamples,
                minimumCoverageSeconds: minimumCoverageSeconds(for: chunkCount),
                realtimeFactor: foregroundRealtimeFactor(for: chunkCount),
                remainingWorkSafetyMarginSeconds: foregroundRemainingWorkSafetyMarginSeconds
            )
            let leadProtectedSamples = leadProtectedBufferedSampleCount(
                remainingEstimatedSamples: remainingEstimatedSamples,
                realtimeFactor: foregroundRealtimeFactor(for: chunkCount),
                minimumLeadRatio: minimumLeadRatio
            )
            return max(deterministicRunwaySamples, leadProtectedSamples)
        }

        let minimumCoverageSamples = Int(sampleRate * minimumCoverageSeconds(for: chunkCount))
        let leadRatio = startupLeadRatio(for: chunkCount)
        let startupLeadProtectedSamples = Int(
            ceil(Double(remainingEstimatedSamples) * leadRatio)
        )

        return max(
            requiredStartSamples,
            minimumCoverageSamples,
            startupLeadProtectedSamples
        )
    }

    static func deterministicBackgroundContinuationSampleCount(
        sampleRate: Double,
        chunkCount: Int,
        remainingEstimatedSamples: Int,
        minimumCoverageSeconds: Double,
        realtimeFactor: Double,
        remainingWorkSafetyMarginSeconds: Double,
        minimumLeadRatio: Double
    ) -> Int {
        let requiredStartSamples = backgroundContinuationRequiredStartSampleCount(
            sampleRate: sampleRate,
            chunkCount: chunkCount
        )
        let deterministicRunwaySamples = runwayBufferedSampleCount(
            sampleRate: sampleRate,
            remainingEstimatedSamples: remainingEstimatedSamples,
            requiredStartSamples: requiredStartSamples,
            minimumCoverageSeconds: minimumCoverageSeconds,
            realtimeFactor: realtimeFactor,
            remainingWorkSafetyMarginSeconds: remainingWorkSafetyMarginSeconds
        )
        let leadProtectedSamples = leadProtectedBufferedSampleCount(
            remainingEstimatedSamples: remainingEstimatedSamples,
            realtimeFactor: realtimeFactor,
            minimumLeadRatio: minimumLeadRatio
        )

        return max(deterministicRunwaySamples, leadProtectedSamples)
    }

    static func minimumCoverageSeconds(for chunkCount: Int) -> Double {
        switch chunkCount {
        case (ultraLongFormChunkThreshold + 1)...:
            return ultraLongFormMinimumCoverageSeconds
        case (longFormChunkThreshold + 1)...:
            return longFormMinimumCoverageSeconds
        case 1:
            return singleChunkMinimumCoverageSeconds
        default:
            return multiChunkMinimumCoverageSeconds
        }
    }

    static func startupLeadRatio(for chunkCount: Int) -> Double {
        switch chunkCount {
        case (ultraLongFormChunkThreshold + 1)...:
            return ultraLongFormStartupLeadRatio
        case (longFormChunkThreshold + 1)...:
            return longFormStartupLeadRatio
        default:
            return minimumLeadRatio
        }
    }

    static func minimumCompletedSegmentLead(for chunkCount: Int) -> Int {
        switch chunkCount {
        case (ultraLongFormChunkThreshold + 1)...:
            return 3
        case (longFormChunkThreshold + 1)...:
            return 2
        default:
            return 1
        }
    }

    /// The background factor; a synthesis that keeps its speed in the background uses the
    /// foreground factor.
    static func backgroundRealtimeFactor(for chunkCount: Int, synthesisKeepsSpeedInBackground: Bool) -> Double {
        guard synthesisKeepsSpeedInBackground == false else {
            return foregroundRealtimeFactor(for: chunkCount)
        }
        return backgroundRealtimeFactor(for: chunkCount)
    }

    static func backgroundRealtimeFactor(for chunkCount: Int) -> Double {
        switch chunkCount {
        case (ultraLongFormChunkThreshold + 1)...:
            return ultraLongFormBackgroundRealtimeFactor
        case (longFormChunkThreshold + 1)...:
            return longFormBackgroundRealtimeFactor
        default:
            return conservativeBackgroundRealtimeFactor
        }
    }

    static func foregroundRealtimeFactor(for chunkCount: Int) -> Double {
        switch chunkCount {
        case (ultraLongFormChunkThreshold + 1)...:
            return ultraLongFormForegroundRealtimeFactor
        case (longFormChunkThreshold + 1)...:
            return longFormForegroundRealtimeFactor
        default:
            return conservativeForegroundRealtimeFactor
        }
    }
}
