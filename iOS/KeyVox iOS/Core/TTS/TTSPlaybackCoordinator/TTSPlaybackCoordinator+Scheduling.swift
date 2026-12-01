import AVFoundation
import Foundation
import KeyVoxTTS

extension TTSPlaybackCoordinator {
    func schedule(_ frame: KeyVoxTTSAudioFrame) {
        if totalGeneratedSampleCount == 0 && frame.sampleCount > 0 {
            SpeakBenchmarkLog.write("first frame chunk=\(frame.chunkIndex + 1)/\(frame.chunkCount) samples=\(frame.sampleCount)")
        }
        if frame.isChunkFinalBatch, let generated = frame.chunkGeneratedSampleCount, let duration = frame.chunkGenerationDurationSeconds, duration > 0 {
            SpeakBenchmarkLog.write("chunk \(frame.chunkIndex + 1)/\(frame.chunkCount) audioSec=\(String(format: "%.2f", Double(generated) / 24_000)) genSec=\(String(format: "%.2f", duration)) realtimeX=\(String(format: "%.2f", Double(generated) / 24_000 / duration)) queuedSec=\(String(format: "%.2f", Double(queuedSampleCount) / 24_000))")
        }
        synthesisThroughput.record(frame)
        lastObservedChunkCount = frame.chunkCount
        lastObservedRemainingEstimatedSamples = frame.estimatedRemainingSampleCount
        if fastModeEnabled,
           !isReplayingCachedAudio,
           !hasObservedFastModeBackgroundSafeCompute,
           frame.computeMode == .backgroundSafe {
            hasObservedFastModeBackgroundSafeCompute = true
            notifyFastModeBackgroundSafetyChanged()
        }
        recordCompletedFastModeSegmentIfNeeded(from: frame)
        updateStreamingPlaybackProgressEstimate(using: frame)

        if frame.samples.isEmpty {
            handleChunkBoundary(frame)
            resumeIfBufferedEnough()
            emitPlaybackProgress()
            notifyFastModeBackgroundSafetyChanged()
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

            let (requiredBufferedSamples, silentStartRequirement) = startupRequirement(for: frame)
            activeRequiredStartSampleCount = requiredBufferedSamples
            activeSilentStartSampleCount = max(activeSilentStartSampleCount, silentStartRequirement)
            let requiredBufferedSeconds = Double(requiredBufferedSamples) / playbackFormat.sampleRate
            let hasEnoughBufferedAudio = queuedSampleCount >= activeSilentStartSampleCount
            let hasObservedChunkRunway = canStartFastModeSegmentedPlayback(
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

        scheduleBuffer(buffer, chunkDebugID: frame.chunkDebugID, chunkIndex: frame.chunkIndex)
        resumeIfBufferedEnough()
        emitPlaybackProgress()
        notifyFastModeBackgroundSafetyChanged()
    }

    /// The audio playback must hold before it starts: the shortest start it may take, and the
    /// buffer it waits for. A synthesis that outruns playback starts on the shortest start in Fast
    /// Mode, and in Normal Mode on the buffer that lets playback go on in the background.
    func startupRequirement(for frame: KeyVoxTTSAudioFrame) -> (requiredStartSamples: Int, silentStartSamples: Int) {
        if synthesisThroughput.outrunsPlayback {
            guard fastModeEnabled == false else {
                let requiredStartSamples = Int(
                    playbackFormat.sampleRate * TTSPlaybackCoordinatorBufferingPolicy.fastModeSingleChunkStartBufferedSeconds
                )
                return (requiredStartSamples, requiredStartSamples)
            }
            let requiredStartSamples = normalModeRequiredStartSampleCount(for: frame.chunkCount)
            let backgroundContinuationSamples = backgroundContinuationBufferedSampleCount(
                for: frame.chunkCount,
                remainingEstimatedSamples: frame.estimatedRemainingSampleCount
            )
            return (requiredStartSamples, max(requiredStartSamples, backgroundContinuationSamples))
        }

        let requiredStartSamples = fastModeEnabled
            ? fastModeRequiredStartSampleCount(for: frame.chunkCount)
            : normalModeRequiredStartSampleCount(for: frame.chunkCount)
        let silentStartSamples = fastModeEnabled
            ? fastModeStartupBufferedSampleCount(
                for: frame.chunkCount,
                remainingEstimatedSamples: frame.estimatedRemainingSampleCount
            )
            : normalModeBufferedSampleCount(
                for: frame.chunkCount,
                remainingEstimatedSamples: frame.estimatedRemainingSampleCount,
                requiredStartSamples: requiredStartSamples,
                minimumCoverageSeconds: TTSPlaybackCoordinatorBufferingPolicy.returnToHostRunwaySeconds,
                realtimeFactor: backgroundRealtimeFactor(for: frame.chunkCount),
                remainingWorkSafetyMarginSeconds: TTSPlaybackCoordinatorBufferingPolicy.remainingWorkSafetyMarginSeconds,
                allowFullRemainingDeficit: false
            )
        return (requiredStartSamples, silentStartSamples)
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

            let (requiredBufferedSamples, silentStartRequirement) = startupRequirement(for: frame)
            activeRequiredStartSampleCount = requiredBufferedSamples
            activeSilentStartSampleCount = max(activeSilentStartSampleCount, silentStartRequirement)
            let requiredBufferedSeconds = Double(requiredBufferedSamples) / playbackFormat.sampleRate
            let hasEnoughBufferedAudio = queuedSampleCount >= activeSilentStartSampleCount
            let hasObservedChunkRunway = canStartFastModeSegmentedPlayback(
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
        notifyFastModeBackgroundSafetyChanged()
        let sessionID = playbackSessionID

        let startPlayback = { [weak self] in
            guard let self else { return }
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
                SpeakBenchmarkLog.write("audible start bufferedSec=\(String(format: "%.2f", Double(bufferedSamples) / 24_000)) outruns=\(self.synthesisThroughput.outrunsPlayback) dependableRealtimeFactor=\(self.synthesisThroughput.dependableRealtimeFactor.map { String(format: "%.2f", $0) } ?? "none")")
                self.emitPlaybackProgress()
                self.notifyFastModeBackgroundSafetyChanged()
                self.onPlaybackStarted?()
            }
        }

        if preparationCompletionDelaySeconds > 0 {
            Self.log(
                "Preparation reached 100%; delaying playback start by \(String(format: "%.3f", preparationCompletionDelaySeconds))s"
            )
            DispatchQueue.main.asyncAfter(deadline: .now() + preparationCompletionDelaySeconds) {
                startPlayback()
            }
        } else {
            startPlayback()
        }
    }

    func scheduleBuffer(
        _ buffer: AVAudioPCMBuffer,
        chunkDebugID: String,
        chunkIndex: Int?,
        startDelay: TimeInterval? = nil
    ) {
        let sessionID = playbackSessionID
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
        playerNode.scheduleBuffer(buffer) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard self.playbackSessionID == sessionID else { return }
                self.queuedBufferCount = max(0, self.queuedBufferCount - 1)
                self.queuedSampleCount = max(0, self.queuedSampleCount - sampleCount)
                if self.queuedBufferCount == 0, self.isFinishing == false, self.isPaused == false, self.didStartPlayback {
                    SpeakBenchmarkLog.write("UNDERRUN generatedSec=\(String(format: "%.2f", Double(self.totalGeneratedSampleCount) / 24_000))")
                }
                self.emitPlaybackProgress()
                self.notifyFastModeBackgroundSafetyChanged()
                self.finishIfPossible()
            }
        }
    }
}
