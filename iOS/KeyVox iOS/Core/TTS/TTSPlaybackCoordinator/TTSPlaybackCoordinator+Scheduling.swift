import AVFoundation
import Foundation
import KeyVoxTTS

extension TTSPlaybackCoordinator {
    func schedule(_ frame: KeyVoxTTSAudioFrame) {
        lastObservedChunkCount = frame.chunkCount
        lastObservedRemainingEstimatedSamples = frame.estimatedRemainingSampleCount
        if !isReplayingCachedAudio,
           !hasObservedBackgroundSafeCompute,
           frame.computeMode == .backgroundSafe {
            hasObservedBackgroundSafeCompute = true
            notifyBackgroundSafetyChanged()
        }
        recordCompletedSegmentIfNeeded(from: frame)
        updateStreamingPlaybackProgressEstimate(using: frame)
        if didStartPlayback, synthesisKeepsSpeedInBackground, !isReplayingCachedAudio {
            recordComputeRunway(for: frame)
        }

        if frame.samples.isEmpty {
            handleChunkBoundary(frame)
            resumeIfBufferedEnough()
            emitPlaybackProgress()
            notifyBackgroundSafetyChanged()
            return
        }

        totalGeneratedSampleCount += frame.sampleCount
        activePlaybackSamples.append(contentsOf: frame.samples)
        guard let buffer = makeBuffer(from: frame.samples) else {
            handleFailure(KeyVoxTTSError.inferenceFailure(String(localized: "PocketTTS produced an invalid audio frame.", comment: "Error shown when KeyVox Speak playback fails. PocketTTS is a brand name and stays in English.")))
            return
        }

        if didStartPlayback == false {
            pendingStartBuffers.append(buffer)
            queuedSampleCount += frame.sampleCount

            let isLastChunk = frame.chunkIndex == frame.chunkCount - 1
            if frame.isChunkFinalBatch {
                completedChunkCountBeforeStart += 1
            } else if frame.chunkIndex > 0 {
                hasBufferedIntoNextChunk = true
            }

            guard synthesisKeepsSpeedInBackground == false else {
                startOnComputeRunwayIfReady(for: frame)
                return
            }

            let requiredBufferedSamples = requiredStartSampleCount(for: frame.chunkCount)
            activeRequiredStartSampleCount = requiredBufferedSamples
            let silentStartRequirement = startupBufferedSampleCount(
                for: frame.chunkCount,
                remainingEstimatedSamples: frame.estimatedRemainingSampleCount
            )
            activeSilentStartSampleCount = max(activeSilentStartSampleCount, silentStartRequirement)
            let requiredBufferedSeconds = Double(requiredBufferedSamples) / playbackFormat.sampleRate
            let hasEnoughBufferedAudio = queuedSampleCount >= activeSilentStartSampleCount
            let hasObservedChunkRunway = canStartSegmentedPlayback(
                chunkCount: frame.chunkCount,
                hasEnoughBufferedAudio: hasEnoughBufferedAudio
            )
            onPreparationProgress?(
                min(queuedSampleCount, activeSilentStartSampleCount),
                activeSilentStartSampleCount,
                false
            )
            Self.log(
                "Prebuffering chunk=\(frame.chunkIndex + 1)/\(frame.chunkCount) chunkID=\(frame.chunkDebugID) frameIndex=\(frame.frameIndex) queuedSamples=\(queuedSampleCount) requiredSamples=\(requiredBufferedSamples) silentStartSamples=\(activeSilentStartSampleCount) remainingEstimatedSamples=\(frame.estimatedRemainingSampleCount) requiredSeconds=\(String(format: "%.3f", requiredBufferedSeconds))"
            )
            if hasObservedChunkRunway || (isLastChunk && frame.isChunkFinalBatch) {
                flushPendingStartBuffers()
            }
            return
        }

        // A frame that arrives during a fade-out is kept and scheduled once playback has halted.
        if isFadingOut == false {
            scheduleBuffer(buffer, chunkDebugID: frame.chunkDebugID, chunkIndex: frame.chunkIndex)
        }
        resumeIfBufferedEnough()
        emitPlaybackProgress()
        notifyBackgroundSafetyChanged()
    }

    func updateStreamingPlaybackProgressEstimate(using frame: KeyVoxTTSAudioFrame) {
        let observedTotalSampleCount = totalGeneratedSampleCount + frame.sampleCount + frame.estimatedRemainingSampleCount
        let minimumStableSampleCount = max(totalScheduledSampleCount, currentPlaybackSampleOffset)

        guard totalEstimatedPlaybackSampleCount > 0 else {
            totalEstimatedPlaybackSampleCount = max(observedTotalSampleCount, minimumStableSampleCount)
            return
        }

        if didStartPlayback {
            totalEstimatedPlaybackSampleCount = max(
                minimumStableSampleCount,
                min(totalEstimatedPlaybackSampleCount, observedTotalSampleCount)
            )
        } else {
            totalEstimatedPlaybackSampleCount = max(observedTotalSampleCount, minimumStableSampleCount)
        }
    }

    func handleChunkBoundary(_ frame: KeyVoxTTSAudioFrame) {
        let isLastChunk = frame.chunkIndex == frame.chunkCount - 1

        if didStartPlayback == false {
            if frame.isChunkFinalBatch {
                completedChunkCountBeforeStart += 1
            } else if frame.chunkIndex > 0 {
                hasBufferedIntoNextChunk = true
            }

            guard synthesisKeepsSpeedInBackground == false else {
                startOnComputeRunwayIfReady(for: frame)
                return
            }

            let requiredBufferedSamples = requiredStartSampleCount(for: frame.chunkCount)
            activeRequiredStartSampleCount = requiredBufferedSamples
            let silentStartRequirement = startupBufferedSampleCount(
                for: frame.chunkCount,
                remainingEstimatedSamples: frame.estimatedRemainingSampleCount
            )
            activeSilentStartSampleCount = max(activeSilentStartSampleCount, silentStartRequirement)
            let requiredBufferedSeconds = Double(requiredBufferedSamples) / playbackFormat.sampleRate
            let hasEnoughBufferedAudio = queuedSampleCount >= activeSilentStartSampleCount
            let hasObservedChunkRunway = canStartSegmentedPlayback(
                chunkCount: frame.chunkCount,
                hasEnoughBufferedAudio: hasEnoughBufferedAudio
            )
            onPreparationProgress?(
                min(queuedSampleCount, activeSilentStartSampleCount),
                activeSilentStartSampleCount,
                false
            )
            Self.log(
                "Prebuffering chunk=\(frame.chunkIndex + 1)/\(frame.chunkCount) chunkID=\(frame.chunkDebugID) frameIndex=\(frame.frameIndex) queuedSamples=\(queuedSampleCount) requiredSamples=\(requiredBufferedSamples) silentStartSamples=\(activeSilentStartSampleCount) remainingEstimatedSamples=\(frame.estimatedRemainingSampleCount) requiredSeconds=\(String(format: "%.3f", requiredBufferedSeconds))"
            )
            if hasObservedChunkRunway || (isLastChunk && frame.isChunkFinalBatch) {
                flushPendingStartBuffers()
            }
        }
    }

    func makeBuffer(from samples: [Float]) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: playbackFormat,
            frameCapacity: AVAudioFrameCount(samples.count)
        ) else {
            return nil
        }

        buffer.frameLength = AVAudioFrameCount(samples.count)
        guard let channel = buffer.floatChannelData?.pointee else {
            return nil
        }

        samples.withUnsafeBufferPointer { source in
            guard let baseAddress = source.baseAddress else { return }
            channel.update(from: baseAddress, count: samples.count)
        }
        return buffer
    }

    func flushPendingStartBuffers() {
        guard didStartPlayback == false else { return }
        guard !pendingStartBuffers.isEmpty else { return }

        let buffered = pendingStartBuffers
        pendingStartBuffers.removeAll(keepingCapacity: true)
        queuedSampleCount = 0
        let bufferedSamples = buffered.reduce(0) { $0 + Int($1.frameLength) }
        var startDelay: TimeInterval = 0

        for buffer in buffered {
            scheduleBuffer(
                buffer,
                chunkDebugID: "startup-buffer",
                chunkIndex: nil,
                startDelay: startDelay
            )
            startDelay += TimeInterval(buffer.frameLength) / playbackFormat.sampleRate
        }

        didStartPlayback = true
        onPreparationProgress?(activeSilentStartSampleCount, activeSilentStartSampleCount, false)
        onPreparationCompleted?()
        notifyBackgroundSafetyChanged()
        let sessionID = playbackSessionID

        Task { @MainActor [weak self] in
            guard let self else { return }
            guard self.playbackSessionID == sessionID else { return }
            do {
                try await self.ensureAudioEngineReadyForPlayback(context: "startupBuffer")
            } catch {
                guard self.playbackSessionID == sessionID else { return }
                self.handleFailure(error)
                return
            }
            guard self.playbackSessionID == sessionID else { return }
            self.playerNode.play()
            self.startPlaybackProgressTimer()
            self.onPreparationProgress?(self.activeSilentStartSampleCount, self.activeSilentStartSampleCount, true)
            Self.log("Playback started with bufferedSamples=\(bufferedSamples) queuedBuffers=\(self.queuedBufferCount)")
            self.emitPlaybackProgress()
            self.notifyBackgroundSafetyChanged()
            self.onPlaybackStarted?()
        }
    }

    func scheduleBuffer(
        _ buffer: AVAudioPCMBuffer,
        chunkDebugID: String,
        chunkIndex: Int?,
        startDelay: TimeInterval? = nil
    ) {
        let sessionID = playbackSessionID
        let bufferGenerationID = scheduledBufferGenerationID
        let sampleCount = Int(buffer.frameLength)
        queuedBufferCount += 1
        queuedSampleCount += sampleCount
        totalScheduledSampleCount += sampleCount
        let queuedSeconds = Double(queuedSampleCount) / playbackFormat.sampleRate
        if queuedBufferCount == 1 || queuedSeconds < 0.25 {
            Self.log(
                "Scheduling buffer chunk=\(chunkIndex.map { String($0 + 1) } ?? "-") chunkID=\(chunkDebugID) sampleCount=\(sampleCount) queuedBuffers=\(queuedBufferCount) queuedSeconds=\(String(format: "%.3f", queuedSeconds))"
            )
        }
        let placement = seekHandoverPlacementForNextBuffer(sampleCount: sampleCount)
        playerNode.scheduleBuffer(
            buffer,
            at: placement.map { AVAudioTime(sampleTime: $0.playerSampleTime, atRate: playbackFormat.sampleRate) },
            options: placement?.takesOver == true ? .interrupts : []
        ) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard self.playbackSessionID == sessionID,
                      self.scheduledBufferGenerationID == bufferGenerationID else { return }
                self.queuedBufferCount = max(0, self.queuedBufferCount - 1)
                self.queuedSampleCount = max(0, self.queuedSampleCount - sampleCount)
                self.emitPlaybackProgress()
                self.notifyBackgroundSafetyChanged()
                self.finishIfPossible()
            }
        }
    }
}
