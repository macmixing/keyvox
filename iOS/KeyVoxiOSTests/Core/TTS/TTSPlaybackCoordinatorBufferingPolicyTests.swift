import Foundation
import Testing
@testable import KeyVox_iOS

struct TTSPlaybackCoordinatorBufferingPolicyTests {
    @Test func gpuBackgroundSynthesisCountsOnTheForegroundFactor() {
        for chunkCount in [1, 8, 25, 65] {
            #expect(
                TTSPlaybackCoordinatorBufferingPolicy.backgroundRealtimeFactor(
                    for: chunkCount,
                    synthesisKeepsSpeedInBackground: true
                ) == TTSPlaybackCoordinatorBufferingPolicy.foregroundRealtimeFactor(for: chunkCount)
            )
        }
    }

    @Test func cpuBackgroundSynthesisKeepsTheBackgroundFactor() {
        for chunkCount in [1, 8, 25, 65] {
            #expect(
                TTSPlaybackCoordinatorBufferingPolicy.backgroundRealtimeFactor(
                    for: chunkCount,
                    synthesisKeepsSpeedInBackground: false
                ) == TTSPlaybackCoordinatorBufferingPolicy.backgroundRealtimeFactor(for: chunkCount)
            )
        }
    }

    @Test func coverageFloorScalesByChunkTier() {
        #expect(TTSPlaybackCoordinatorBufferingPolicy.minimumCoverageSeconds(for: 1) == 1.8)
        #expect(TTSPlaybackCoordinatorBufferingPolicy.minimumCoverageSeconds(for: 8) == 1.35)
        #expect(TTSPlaybackCoordinatorBufferingPolicy.minimumCoverageSeconds(for: 25) == 2.4)
        #expect(TTSPlaybackCoordinatorBufferingPolicy.minimumCoverageSeconds(for: 65) == 3.2)
    }

    @Test func segmentLeadScalesByChunkTier() {
        #expect(TTSPlaybackCoordinatorBufferingPolicy.minimumCompletedSegmentLead(for: 2) == 1)
        #expect(TTSPlaybackCoordinatorBufferingPolicy.minimumCompletedSegmentLead(for: 30) == 2)
        #expect(TTSPlaybackCoordinatorBufferingPolicy.minimumCompletedSegmentLead(for: 80) == 3)
    }

    @Test func startupLeadRatioScalesByChunkTier() {
        #expect(TTSPlaybackCoordinatorBufferingPolicy.startupLeadRatio(for: 8) == 0.10)
        #expect(
            TTSPlaybackCoordinatorBufferingPolicy.startupLeadRatio(for: 30)
                == TTSPlaybackCoordinatorBufferingPolicy.longFormStartupLeadRatio
        )
        #expect(
            TTSPlaybackCoordinatorBufferingPolicy.startupLeadRatio(for: 80)
                == TTSPlaybackCoordinatorBufferingPolicy.ultraLongFormStartupLeadRatio
        )
    }

    @Test func startupLeadRatiosMatchCurrentTunings() {
        #expect(TTSPlaybackCoordinatorBufferingPolicy.longFormStartupLeadRatio == 0.28)
        #expect(TTSPlaybackCoordinatorBufferingPolicy.ultraLongFormStartupLeadRatio == 0.34)
    }

    @Test func bufferedSampleCountUsesLongFormCoverageFloorDeterministically() {
        let sampleRate = 24_000.0
        let requiredStartSamples = TTSPlaybackCoordinatorBufferingPolicy.requiredStartSampleCount(
            sampleRate: sampleRate,
            chunkCount: 30
        )

        let bufferedSampleCount = TTSPlaybackCoordinatorBufferingPolicy.runwayBufferedSampleCount(
            sampleRate: sampleRate,
            remainingEstimatedSamples: 120_000,
            requiredStartSamples: requiredStartSamples,
            minimumCoverageSeconds: TTSPlaybackCoordinatorBufferingPolicy.minimumCoverageSeconds(for: 30),
            realtimeFactor: TTSPlaybackCoordinatorBufferingPolicy.foregroundRealtimeFactor(for: 30),
            remainingWorkSafetyMarginSeconds: TTSPlaybackCoordinatorBufferingPolicy.foregroundRemainingWorkSafetyMarginSeconds
        )

        #expect(bufferedSampleCount >= Int(sampleRate * TTSPlaybackCoordinatorBufferingPolicy.longFormMinimumCoverageSeconds))
    }

    @Test func longFormForegroundRealtimeFactorMatchesTheMeasuredEnvelope() {
        #expect(TTSPlaybackCoordinatorBufferingPolicy.foregroundRealtimeFactor(for: 42) == 0.62)
        #expect(TTSPlaybackCoordinatorBufferingPolicy.foregroundRealtimeFactor(for: 80) == 0.56)
    }

    @Test func backgroundSafetyRequiresFullThresholdBeforeEnteringSafeState() {
        #expect(
            TTSPlaybackCoordinatorBufferingPolicy.isBackgroundSafe(
                queuedSampleCount: 9_999,
                requiredSampleCount: 10_000,
                wasSafe: false
            ) == false
        )

        #expect(
            TTSPlaybackCoordinatorBufferingPolicy.isBackgroundSafe(
                queuedSampleCount: 10_000,
                requiredSampleCount: 10_000,
                wasSafe: false
            ) == true
        )
    }

    @Test func backgroundSafetyUsesReleaseHysteresisAfterEnteringSafeState() {
        #expect(
            TTSPlaybackCoordinatorBufferingPolicy.isBackgroundSafe(
                queuedSampleCount: 9_250,
                requiredSampleCount: 10_000,
                wasSafe: true
            ) == true
        )

        #expect(
            TTSPlaybackCoordinatorBufferingPolicy.isBackgroundSafe(
                queuedSampleCount: 9_199,
                requiredSampleCount: 10_000,
                wasSafe: true
            ) == false
        )
    }

    @Test func backgroundContinuationSampleCountDoesNotCapLongFormRemainingWorkAtNinetySeconds() {
        let sampleRate = 24_000.0
        let remainingEstimatedSamples = 4_667_520

        let bufferedSampleCount =
            TTSPlaybackCoordinatorBufferingPolicy.deterministicBackgroundContinuationSampleCount(
                sampleRate: sampleRate,
                chunkCount: 42,
                remainingEstimatedSamples: remainingEstimatedSamples,
                minimumCoverageSeconds: TTSPlaybackCoordinatorBufferingPolicy.returnToHostRunwaySeconds,
                realtimeFactor: TTSPlaybackCoordinatorBufferingPolicy.backgroundRealtimeFactor(for: 42),
                remainingWorkSafetyMarginSeconds: TTSPlaybackCoordinatorBufferingPolicy.remainingWorkSafetyMarginSeconds,
                minimumLeadRatio: TTSPlaybackCoordinatorBufferingPolicy.minimumLeadRatio
            )

        #expect(bufferedSampleCount > Int(sampleRate * 90.0))
    }

    @Test func backgroundContinuationSampleCountMatchesFullRemainingWorkDeficitForLongForm() {
        let sampleRate = 24_000.0
        let remainingEstimatedSamples = 4_667_520
        let realtimeFactor = TTSPlaybackCoordinatorBufferingPolicy.backgroundRealtimeFactor(for: 42)
        let remainingEstimatedSeconds = Double(remainingEstimatedSamples) / sampleRate
        let expectedRequiredSeconds = min(
            remainingEstimatedSeconds,
            (remainingEstimatedSeconds * ((1.0 / realtimeFactor) - 1.0))
                + TTSPlaybackCoordinatorBufferingPolicy.remainingWorkSafetyMarginSeconds
        )

        let bufferedSampleCount =
            TTSPlaybackCoordinatorBufferingPolicy.deterministicBackgroundContinuationSampleCount(
                sampleRate: sampleRate,
                chunkCount: 42,
                remainingEstimatedSamples: remainingEstimatedSamples,
                minimumCoverageSeconds: TTSPlaybackCoordinatorBufferingPolicy.returnToHostRunwaySeconds,
                realtimeFactor: realtimeFactor,
                remainingWorkSafetyMarginSeconds: TTSPlaybackCoordinatorBufferingPolicy.remainingWorkSafetyMarginSeconds,
                minimumLeadRatio: TTSPlaybackCoordinatorBufferingPolicy.minimumLeadRatio
            )

        #expect(bufferedSampleCount == Int(expectedRequiredSeconds * sampleRate))
    }

    @Test func longFormStartupUsesRaisedLeadRatioInsteadOfCoverageFloorOnly() {
        let sampleRate = 24_000.0
        let remainingEstimatedSamples = 6_533_760
        let bufferedSampleCount = TTSPlaybackCoordinatorBufferingPolicy.startupBufferedSampleCount(
            sampleRate: sampleRate,
            chunkCount: 42,
            remainingEstimatedSamples: remainingEstimatedSamples
        )

        #expect(
            bufferedSampleCount
                == Int(
                    ceil(
                        Double(remainingEstimatedSamples)
                            * TTSPlaybackCoordinatorBufferingPolicy.longFormStartupLeadRatio
                    )
                )
        )
    }

    @Test func ultraLongFormStartupUsesCurrentLeadRatioInsteadOfCoverageFloorOnly() {
        let sampleRate = 24_000.0
        let remainingEstimatedSamples = 8_160_000
        let bufferedSampleCount = TTSPlaybackCoordinatorBufferingPolicy.startupBufferedSampleCount(
            sampleRate: sampleRate,
            chunkCount: 80,
            remainingEstimatedSamples: remainingEstimatedSamples
        )

        #expect(
            bufferedSampleCount
                == Int(
                    ceil(
                        Double(remainingEstimatedSamples)
                            * TTSPlaybackCoordinatorBufferingPolicy.ultraLongFormStartupLeadRatio
                    )
                )
        )
    }
}
