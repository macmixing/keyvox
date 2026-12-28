import AVFoundation
import Foundation
import KeyVoxTTS
import UIKit

extension TTSPlaybackCoordinator {
    func currentReplaySampleOffset() -> Int {
        guard isReplayingCachedAudio else { return 0 }
        guard hasConfiguredAudioGraph else { return replayPausedSampleOffset }
        guard let renderTime = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: renderTime) else {
            return replayPausedSampleOffset
        }

        let currentOffset = replayStartSampleOffset + playedSampleCount(atPlayerSampleTime: playerTime.sampleTime)
        return min(max(0, currentOffset), replayablePlaybackSamples.count)
    }

    var bufferedSeconds: Double {
        Double(queuedSampleCount) / playbackFormat.sampleRate
    }

    func recordCompletedSegmentIfNeeded(from frame: KeyVoxTTSAudioFrame) {
        guard frame.isChunkFinalBatch else { return }
        guard let chunkGeneratedSampleCount = frame.chunkGeneratedSampleCount,
              chunkGeneratedSampleCount > 0 else {
            return
        }

        completedSegmentCount += 1
    }

    func canStartSegmentedPlayback(chunkCount: Int, hasEnoughBufferedAudio: Bool) -> Bool {
        guard hasEnoughBufferedAudio else { return false }
        guard chunkCount > 1 else {
            return chunkCount == 1
                ? hasEnoughBufferedAudio
                : completedChunkCountBeforeStart >= 1 && hasBufferedIntoNextChunk && hasEnoughBufferedAudio
        }

        let requiredCompletedSegments = minimumCompletedSegmentLead(for: chunkCount)

        return completedSegmentCount >= requiredCompletedSegments
            && completedChunkCountBeforeStart >= requiredCompletedSegments
            && hasBufferedIntoNextChunk
    }

    func shouldDelayResumeUntilBuffered() -> Bool {
        guard !isReplayingCachedAudio else { return false }
        // A pause only adds to the buffer of a synthesis that keeps its speed in the background, so
        // the runway playback started on still holds.
        guard synthesisKeepsSpeedInBackground == false else { return false }
        return queuedSampleCount < deterministicBufferedSampleCount(
            for: lastObservedChunkCount,
            remainingEstimatedSamples: lastObservedRemainingEstimatedSamples
        )
    }

    func resumeIfBufferedEnough() {
        guard isWaitingForResumeBuffer else { return }
        let requiredSamples = deterministicBufferedSampleCount(
            for: lastObservedChunkCount,
            remainingEstimatedSamples: lastObservedRemainingEstimatedSamples
        )
        guard queuedSampleCount >= requiredSamples || (isFinishing && queuedSampleCount > 0) else { return }
        isWaitingForResumeBuffer = false
        let sessionID = playbackSessionID

        Task { @MainActor [weak self] in
            guard let self else { return }
            guard self.playbackSessionID == sessionID else { return }
            do {
                try await self.ensureAudioEngineReadyForPlayback(context: "resumeIfBufferedEnough")
            } catch {
                guard self.playbackSessionID == sessionID else { return }
                self.handleFailure(error)
                return
            }
            guard self.playbackSessionID == sessionID else { return }

            self.playerNode.play()
            self.isPaused = false
            if self.isReplayingCachedAudio {
                self.replayPausedSampleOffset = 0
            }
            self.startPlaybackProgressTimer()
            self.emitPlaybackProgress()
            Self.log(
                "Playback resumed after buffer refill. queuedSeconds=\(String(format: "%.3f", self.bufferedSeconds)) requiredSeconds=\(String(format: "%.3f", Double(requiredSamples) / self.playbackFormat.sampleRate)) generatedSeconds=\(String(format: "%.3f", Double(self.totalGeneratedSampleCount) / self.playbackFormat.sampleRate))"
            )
            self.notifyBackgroundSafetyChanged()
            self.onPlaybackResumed?()
        }
    }

    func startPlaybackProgressTimer() {
        stopPlaybackProgressTimer()

        if UIApplication.shared.applicationState == .background {
            startBackgroundPlaybackProgressTimer()
            return
        }

        let displayLink = CADisplayLink(target: self, selector: #selector(handlePlaybackProgressDisplayLinkTick))
        if #available(iOS 15.0, *) {
            displayLink.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        } else {
            displayLink.preferredFramesPerSecond = 60
        }
        playbackProgressDisplayLink = displayLink
        displayLink.add(to: .main, forMode: .common)
    }

    func stopPlaybackProgressTimer() {
        playbackProgressDisplayLink?.invalidate()
        playbackProgressDisplayLink = nil
        backgroundPlaybackProgressTimer?.invalidate()
        backgroundPlaybackProgressTimer = nil
    }

    func startBackgroundPlaybackProgressTimer() {
        guard backgroundPlaybackProgressTimer == nil else { return }

        let timer = Timer(
            timeInterval: 1,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.emitPlaybackProgress()
            }
        }
        backgroundPlaybackProgressTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc
    func handlePlaybackProgressDisplayLinkTick() {
        emitPlaybackProgress()
    }

    func emitPlaybackProgress(_ overrideProgress: Double? = nil) {
        let progress = overrideProgress ?? currentPlaybackProgress
        onPlaybackProgressChanged?(min(1, max(0, progress)))
    }

    var currentPlaybackProgress: Double {
        let denominator = currentPlaybackProgressDenominator
        guard denominator > 0 else { return 0 }
        return Double(currentPlaybackSampleOffset) / Double(denominator)
    }

    var currentPlaybackProgressDenominator: Int {
        if isReplayingCachedAudio {
            return replayablePlaybackSamples.count
        }
        return max(totalEstimatedPlaybackSampleCount, totalScheduledSampleCount)
    }

    var currentPlaybackSampleOffset: Int {
        if isReplayingCachedAudio {
            return currentReplaySampleOffset()
        }
        guard hasConfiguredAudioGraph else {
            let playedSamples = max(0, totalScheduledSampleCount - queuedSampleCount)
            return min(playedSamples, currentPlaybackProgressDenominator)
        }
        guard let renderTime = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: renderTime) else {
            let playedSamples = max(0, totalScheduledSampleCount - queuedSampleCount)
            return min(playedSamples, currentPlaybackProgressDenominator)
        }
        let playedSamples = liveSeekBaseSampleOffset + playedSampleCount(atPlayerSampleTime: playerTime.sampleTime)
        return min(playedSamples, currentPlaybackProgressDenominator)
    }

    var currentPlaybackSeconds: Double {
        Double(currentPlaybackSampleOffset) / playbackFormat.sampleRate
    }

    var totalPlaybackSeconds: Double {
        let denominator = currentPlaybackProgressDenominator
        guard denominator > 0 else { return 0 }
        return Double(denominator) / playbackFormat.sampleRate
    }

    func notifyBackgroundSafetyChanged() {
        refreshBackgroundSafetyState()
        onBackgroundSafetyChanged?(
            backgroundSafetyProgress,
            isBackgroundSafeState
        )
    }

    func refreshBackgroundSafetyState() {
        guard didStartPlayback, !isReplayingCachedAudio else {
            isBackgroundSafeState = false
            return
        }
        // Leaving the app does not slow a synthesis that keeps its speed in the background, so the
        // compute runway playback started on carries on unchanged there.
        guard synthesisKeepsSpeedInBackground == false else {
            isBackgroundSafeState = true
            return
        }

        let requiredSamples = backgroundContinuationBufferedSampleCount(
            for: lastObservedChunkCount,
            remainingEstimatedSamples: lastObservedRemainingEstimatedSamples
        )
        isBackgroundSafeState = TTSPlaybackCoordinatorBufferingPolicy.isBackgroundSafe(
            queuedSampleCount: queuedSampleCount,
            requiredSampleCount: requiredSamples,
            wasSafe: isBackgroundSafeState
        )
    }

    func deterministicBufferedSampleCount(for chunkCount: Int, remainingEstimatedSamples: Int) -> Int {
        let requiredStartSamples = requiredStartSampleCount(for: chunkCount)
        let deterministicRunwaySamples = runwayBufferedSampleCount(
            remainingEstimatedSamples: remainingEstimatedSamples,
            requiredStartSamples: requiredStartSamples,
            minimumCoverageSeconds: minimumCoverageSeconds(for: chunkCount),
            realtimeFactor: foregroundRealtimeFactor(for: chunkCount),
            remainingWorkSafetyMarginSeconds: TTSPlaybackCoordinatorBufferingPolicy.foregroundRemainingWorkSafetyMarginSeconds
        )
        let leadProtectedSamples = TTSPlaybackCoordinatorBufferingPolicy.leadProtectedBufferedSampleCount(
            remainingEstimatedSamples: remainingEstimatedSamples,
            realtimeFactor: foregroundRealtimeFactor(for: chunkCount),
            minimumLeadRatio: TTSPlaybackCoordinatorBufferingPolicy.minimumLeadRatio
        )
        return max(deterministicRunwaySamples, leadProtectedSamples)
    }

    func startupBufferedSampleCount(for chunkCount: Int, remainingEstimatedSamples: Int) -> Int {
        TTSPlaybackCoordinatorBufferingPolicy.startupBufferedSampleCount(
            sampleRate: playbackFormat.sampleRate,
            chunkCount: chunkCount,
            remainingEstimatedSamples: remainingEstimatedSamples
        )
    }

    func backgroundContinuationBufferedSampleCount(for chunkCount: Int, remainingEstimatedSamples: Int) -> Int {
        TTSPlaybackCoordinatorBufferingPolicy.deterministicBackgroundContinuationSampleCount(
            sampleRate: playbackFormat.sampleRate,
            chunkCount: chunkCount,
            remainingEstimatedSamples: remainingEstimatedSamples,
            minimumCoverageSeconds: TTSPlaybackCoordinatorBufferingPolicy.returnToHostRunwaySeconds,
            realtimeFactor: backgroundRealtimeFactor(for: chunkCount),
            remainingWorkSafetyMarginSeconds: TTSPlaybackCoordinatorBufferingPolicy.remainingWorkSafetyMarginSeconds,
            minimumLeadRatio: TTSPlaybackCoordinatorBufferingPolicy.minimumLeadRatio
        )
    }

    func requiredStartSampleCount(for chunkCount: Int) -> Int {
        TTSPlaybackCoordinatorBufferingPolicy.requiredStartSampleCount(
            sampleRate: playbackFormat.sampleRate,
            chunkCount: chunkCount
        )
    }

    func runwayBufferedSampleCount(
        remainingEstimatedSamples: Int,
        requiredStartSamples: Int,
        minimumCoverageSeconds: Double,
        realtimeFactor: Double,
        remainingWorkSafetyMarginSeconds: Double
    ) -> Int {
        TTSPlaybackCoordinatorBufferingPolicy.runwayBufferedSampleCount(
            sampleRate: playbackFormat.sampleRate,
            remainingEstimatedSamples: remainingEstimatedSamples,
            requiredStartSamples: requiredStartSamples,
            minimumCoverageSeconds: minimumCoverageSeconds,
            realtimeFactor: realtimeFactor,
            remainingWorkSafetyMarginSeconds: remainingWorkSafetyMarginSeconds
        )
    }

    func minimumCoverageSeconds(for chunkCount: Int) -> Double {
        TTSPlaybackCoordinatorBufferingPolicy.minimumCoverageSeconds(for: chunkCount)
    }

    func minimumCompletedSegmentLead(for chunkCount: Int) -> Int {
        TTSPlaybackCoordinatorBufferingPolicy.minimumCompletedSegmentLead(for: chunkCount)
    }

    /// A synthesis that keeps its speed in the background runs there on the same models as in the
    /// foreground, so the background runway counts on the foreground factor.
    func backgroundRealtimeFactor(for chunkCount: Int) -> Double {
        TTSPlaybackCoordinatorBufferingPolicy.backgroundRealtimeFactor(
            for: chunkCount,
            synthesisKeepsSpeedInBackground: synthesisKeepsSpeedInBackground
        )
    }

    func foregroundRealtimeFactor(for chunkCount: Int) -> Double {
        TTSPlaybackCoordinatorBufferingPolicy.foregroundRealtimeFactor(for: chunkCount)
    }
}
