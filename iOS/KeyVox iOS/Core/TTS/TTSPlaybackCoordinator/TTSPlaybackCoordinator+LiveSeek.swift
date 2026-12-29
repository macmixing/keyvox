import AVFoundation
import Foundation
import KeyVoxTTS

extension TTSPlaybackCoordinator {
    /// Live playback seeks only while a synthesis that keeps its speed in the background plays,
    /// since only its compute runway is measured as it goes.
    var supportsLiveSeek: Bool {
        didStartPlayback
            && isReplayingCachedAudio == false
            && synthesisKeepsSpeedInBackground
            && activePlaybackSamples.isEmpty == false
    }

    var liveSeekRequiredRunwaySampleCount: Int {
        TTSLiveSeekPolicy.requiredRunwaySampleCount(
            activeRequiredStartSampleCount: activeRequiredStartSampleCount,
            activeSilentStartSampleCount: activeSilentStartSampleCount,
            currentLongestWaitSampleCount: liveSeekCurrentLongestWaitSampleCount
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
    /// Running playback hands over to the kept samples without stopping the player node, so the
    /// waveform is never cut. A paused playback stays paused; its player node restarts from the
    /// kept samples.
    @discardableResult
    func seekLivePlayback(toSampleOffset targetSampleOffset: Int) -> Bool {
        guard supportsLiveSeek else { return false }
        completePendingFadeOut()

        let sampleOffset = TTSLiveSeekPolicy.clampedTargetSampleOffset(
            targetSampleOffset,
            seekableEndSampleOffset: liveSeekableEndSampleOffset
        )
        Self.log(
            "Live seek requested=\(targetSampleOffset) sampleOffset=\(sampleOffset) generated=\(activePlaybackSamples.count) requiredRunway=\(liveSeekRequiredRunwaySampleCount) paused=\(isPaused)"
        )

        if let handover = beginSeekHandover() {
            guard rescheduleKeptSamples(from: sampleOffset, fadingOut: handover.fadingOut) else { return false }
        } else {
            guard restartStoppedLivePlayback(from: sampleOffset) else { return false }
            if isPaused == false {
                restartPlayerNodeAfterLiveSeek()
            }
        }
        emitPlaybackProgress()
        notifyBackgroundSafetyChanged()
        finishIfPossible()
        return true
    }

    /// Drops what the player node holds while nothing is playing and schedules the kept samples
    /// again from `sampleOffset`, faded in from silence.
    func restartStoppedLivePlayback(from sampleOffset: Int) -> Bool {
        stopPlayerNodeForLiveSeek()
        return rescheduleKeptSamples(from: sampleOffset, fadingOut: [])
    }

    private func rescheduleKeptSamples(from sampleOffset: Int, fadingOut: [Float]) -> Bool {
        // The buffers the player node held no longer count once these replace them.
        scheduledBufferGenerationID = UUID()
        queuedBufferCount = 0
        queuedSampleCount = 0
        totalScheduledSampleCount = sampleOffset
        liveSeekBaseSampleOffset = sampleOffset
        return scheduleKeptSamples(from: sampleOffset, fadingOut: fadingOut)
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

    /// Drops what the player node holds while nothing is playing. A paused engine still holds
    /// the last moment of the audio it rendered and would play it on resume, so it stops too;
    /// resume starts it again.
    private func stopPlayerNodeForLiveSeek() {
        playerNode.stop()
        seekHandover = nil
        if isPaused {
            audioEngine.stop()
        }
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
