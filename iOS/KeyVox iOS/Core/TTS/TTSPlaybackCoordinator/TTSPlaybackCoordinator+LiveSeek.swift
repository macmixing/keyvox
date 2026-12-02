import AVFoundation
import Foundation
import KeyVoxTTS

extension TTSPlaybackCoordinator {
    /// Live playback seeks only while a synthesis that keeps the GPU in the background plays,
    /// since only its compute runway is measured as it goes.
    var supportsLiveSeek: Bool {
        didStartPlayback
            && isReplayingCachedAudio == false
            && synthesisKeepsSpeedInBackground
            && activePlaybackSamples.isEmpty == false
    }

    var liveSeekRequiredRunwaySampleCount: Int {
        TTSLiveSeekPolicy.requiredRunwaySampleCount(
            latestComputeRunwaySampleCount: latestComputeRunwaySampleCount,
            activeRequiredStartSampleCount: activeRequiredStartSampleCount,
            activeSilentStartSampleCount: activeSilentStartSampleCount
        )
    }

    var liveSeekableEndSampleOffset: Int {
        let generatedSampleCount = activePlaybackSamples.count
        let safeEdge = TTSLiveSeekPolicy.safeEdgeSampleOffset(
            generatedSampleCount: generatedSampleCount,
            requiredRunwaySampleCount: liveSeekRequiredRunwaySampleCount,
            isGenerationComplete: isFinishing
        )
        return TTSLiveSeekPolicy.seekableEndSampleOffset(
            safeEdgeSampleOffset: safeEdge,
            playbackSampleOffset: currentPlaybackSampleOffset,
            generatedSampleCount: generatedSampleCount
        )
    }

    var liveSeekTimeline: TTSLiveSeekTimeline? {
        guard supportsLiveSeek else { return nil }
        return TTSLiveSeekTimeline(
            playedSampleCount: currentPlaybackSampleOffset,
            generatedSampleCount: activePlaybackSamples.count,
            seekableEndSampleCount: liveSeekableEndSampleOffset,
            totalSampleCount: currentPlaybackProgressDenominator,
            sampleRate: playbackFormat.sampleRate
        )
    }

    /// Moves live playback to a sample of the audio generated so far, no further than the
    /// seekable end, and keeps scheduling the frames still to come after it.
    ///
    /// The player node restarts from the kept samples. A paused playback stays paused.
    @discardableResult
    func seekLivePlayback(toSampleOffset targetSampleOffset: Int) -> Bool {
        guard supportsLiveSeek else { return false }

        let sampleOffset = TTSLiveSeekPolicy.clampedTargetSampleOffset(
            targetSampleOffset,
            seekableEndSampleOffset: liveSeekableEndSampleOffset
        )
        Self.log(
            "Live seek requested=\(targetSampleOffset) sampleOffset=\(sampleOffset) generated=\(activePlaybackSamples.count) requiredRunway=\(liveSeekRequiredRunwaySampleCount) paused=\(isPaused)"
        )

        let fadingOut = audibleSamplesForSeekTransition()
        // Drop what the player node holds; the buffers it drops no longer count once stopped.
        scheduledBufferGenerationID = UUID()
        playerNode.stop()
        queuedBufferCount = 0
        queuedSampleCount = 0
        totalScheduledSampleCount = sampleOffset
        liveSeekBaseSampleOffset = sampleOffset

        guard scheduleKeptSamples(from: sampleOffset, fadingOut: fadingOut) else { return false }

        if isPaused == false {
            restartPlayerNodeAfterLiveSeek()
        }
        emitPlaybackProgress()
        notifyBackgroundSafetyChanged()
        finishIfPossible()
        return true
    }

    private func scheduleKeptSamples(from sampleOffset: Int, fadingOut: [Float]) -> Bool {
        let transition = seekTransitionSamples(from: activePlaybackSamples, at: sampleOffset, fadingOut: fadingOut)
        if transition.samples.isEmpty == false {
            guard let buffer = makeBuffer(from: transition.samples) else {
                handleFailure(KeyVoxTTSError.inferenceFailure(String(localized: "PocketTTS produced an invalid audio frame.", comment: "Error shown when KeyVox Speak playback fails. PocketTTS is a brand name and stays in English.")))
                return false
            }
            scheduleBuffer(buffer, chunkDebugID: "live-seek", chunkIndex: nil)
        }
        var cursor = transition.nextSampleOffset
        while cursor < activePlaybackSamples.count {
            let end = min(cursor + keptSamplesBufferSampleCount, activePlaybackSamples.count)
            guard let buffer = makeBuffer(from: Array(activePlaybackSamples[cursor..<end])) else {
                handleFailure(KeyVoxTTSError.inferenceFailure(String(localized: "PocketTTS produced an invalid audio frame.", comment: "Error shown when KeyVox Speak playback fails. PocketTTS is a brand name and stays in English.")))
                return false
            }
            scheduleBuffer(buffer, chunkDebugID: "live-seek", chunkIndex: nil)
            cursor = end
        }
        return true
    }

    private func restartPlayerNodeAfterLiveSeek() {
        if audioEngine.isRunning {
            playerNode.play()
            return
        }

        let sessionID = playbackSessionID
        Task { @MainActor [weak self] in
            guard let self else { return }
            guard self.playbackSessionID == sessionID else { return }
            do {
                try await self.ensureAudioEngineReadyForPlayback(context: "liveSeek")
            } catch {
                guard self.playbackSessionID == sessionID else { return }
                self.handleFailure(error)
                return
            }
            guard self.playbackSessionID == sessionID, self.isPaused == false else { return }
            self.playerNode.play()
        }
    }
}
