import AVFoundation
import KeyVoxTTS
import Testing
@testable import KeyVox_iOS

/// Seeks live playback through simulated synthesis timelines and checks where it lands and that
/// the audio delivered still stays ahead of the audio played after the seek.
@MainActor
struct TTSPlaybackCoordinatorLiveSeekTests {
    private struct Costs {
        let prefillSecondsPerStep: Double
        let secondsPerGenerationStep: Double
    }

    /// About three times faster than playback.
    private static let cool = Costs(prefillSecondsPerStep: 0.005, secondsPerGenerationStep: 0.024)
    /// Barely faster than playback.
    private static let hot = Costs(prefillSecondsPerStep: 0.018, secondsPerGenerationStep: 0.055)
    private static let mediumText = [24, 60, 64, 40, 52, 64, 30, 58, 64, 44, 61, 36, 64]
    private static let longFirstChunkText = [96, 40, 64, 30]

    // MARK: - Where a seek lands

    @Test func seekBackReachesAnywhereInTheGeneratedAudio() throws {
        let deliveries = Self.deliveries(for: Self.mediumText, costs: Self.cool)
        let coordinator = makeCoordinator(synthesisKeepsSpeedInBackground: true)
        let startIndex = try #require(Self.deliver(deliveries, to: coordinator, untilAfterStart: 20))

        #expect(startIndex < deliveries.count)
        #expect(coordinator.seekLivePlayback(toSampleOffset: .max))
        let forwardOffset = coordinator.currentPlaybackSampleOffset
        #expect(forwardOffset > 0)

        let backOffset = forwardOffset / 3
        #expect(coordinator.seekLivePlayback(toSampleOffset: backOffset))
        #expect(coordinator.currentPlaybackSampleOffset == backOffset)
        #expect(coordinator.queuedSampleCount == coordinator.activePlaybackSamples.count - backOffset)

        #expect(coordinator.seekLivePlayback(toSampleOffset: 0))
        #expect(coordinator.currentPlaybackSampleOffset == 0)
        #expect(coordinator.queuedSampleCount == coordinator.activePlaybackSamples.count)
        coordinator.stop(emitCallback: false)
    }

    @Test func seekForwardStopsAtTheSafeEdge() throws {
        let deliveries = Self.deliveries(for: Self.mediumText, costs: Self.cool)
        let coordinator = makeCoordinator(synthesisKeepsSpeedInBackground: true)
        _ = try #require(Self.deliver(deliveries, to: coordinator, untilAfterStart: 20))
        let generatedSampleCount = coordinator.activePlaybackSamples.count
        let requiredRunway = coordinator.liveSeekRequiredRunwaySampleCount

        #expect(requiredRunway >= coordinator.activeRequiredStartSampleCount)
        #expect(requiredRunway >= coordinator.activeSilentStartSampleCount)
        #expect(coordinator.liveSeekableEndSampleOffset == generatedSampleCount - requiredRunway)
        #expect(coordinator.liveSeekTimeline?.seekableEndSampleCount == generatedSampleCount - requiredRunway)

        #expect(coordinator.seekLivePlayback(toSampleOffset: generatedSampleCount))
        #expect(coordinator.currentPlaybackSampleOffset == generatedSampleCount - requiredRunway)
        coordinator.stop(emitCallback: false)
    }

    @Test func seekReachesTheWholeLengthOnceGenerationIsComplete() throws {
        let deliveries = Self.deliveries(for: Self.mediumText, costs: Self.cool)
        let coordinator = makeCoordinator(synthesisKeepsSpeedInBackground: true)
        _ = try #require(Self.deliver(deliveries, to: coordinator, untilAfterStart: deliveries.count))
        coordinator.isFinishing = true
        let generatedSampleCount = coordinator.activePlaybackSamples.count

        #expect(coordinator.seekLivePlayback(toSampleOffset: .max))
        #expect(coordinator.currentPlaybackSampleOffset == generatedSampleCount - 1)
        #expect(coordinator.queuedSampleCount == 1)
        coordinator.stop(emitCallback: false)
    }

    // MARK: - The buffer after a seek

    @Test func bufferAfterAForwardSeekHoldsTheRequiredRunway() throws {
        for costs in [Self.cool, Self.hot] {
            for text in [Self.mediumText, Self.longFirstChunkText] {
                let deliveries = Self.deliveries(for: text, costs: costs)
                let probe = makeCoordinator(synthesisKeepsSpeedInBackground: true)
                let startIndex = try #require(Self.deliver(deliveries, to: probe, untilAfterStart: 0))
                probe.stop(emitCallback: false)

                for seekIndex in stride(from: startIndex, to: deliveries.count - 1, by: 4) {
                    let coordinator = makeCoordinator(synthesisKeepsSpeedInBackground: true)
                    _ = Self.deliver(deliveries, to: coordinator, untilAfterStart: seekIndex - startIndex)
                    let startRunway = coordinator.activeSilentStartSampleCount

                    #expect(coordinator.seekLivePlayback(toSampleOffset: .max))
                    let bufferedSampleCount = coordinator.queuedSampleCount
                    #expect(bufferedSampleCount >= coordinator.liveSeekRequiredRunwaySampleCount
                        || coordinator.currentPlaybackSampleOffset == 0)
                    #expect(bufferedSampleCount >= startRunway || coordinator.currentPlaybackSampleOffset == 0)
                    coordinator.stop(emitCallback: false)

                    // Playing on from the seek, every later delivery arrives before playback reaches it.
                    var deliveredSampleCount = bufferedSampleCount
                    for delivery in deliveries[(seekIndex + 1)...] {
                        let playedSeconds = delivery.time - deliveries[seekIndex].time
                        let deliveredSeconds = Double(deliveredSampleCount) / SimulatedSynthesisTimeline.sampleRate
                        #expect(deliveredSeconds - playedSeconds >= 0)
                        deliveredSampleCount += delivery.frame.sampleCount
                    }
                }
            }
        }
    }

    @Test func seekForwardKeepsTheStartLeadWhileSynthesisKeepsItsPace() throws {
        for costs in [Self.cool, Self.hot] {
            let deliveries = Self.deliveries(for: Self.mediumText, costs: costs)
            let coordinator = makeCoordinator(synthesisKeepsSpeedInBackground: true)
            let startIndex = try #require(Self.deliver(deliveries, to: coordinator, untilAfterStart: 0))

            let startLead = max(coordinator.activeRequiredStartSampleCount, coordinator.activeSilentStartSampleCount)

            for delivery in deliveries[(startIndex + 1)...] {
                coordinator.schedule(delivery.frame)
                // One sample of rounding at most.
                #expect(coordinator.liveSeekRequiredRunwaySampleCount <= startLead + 1)
            }
            coordinator.stop(emitCallback: false)
        }
    }

    @Test func bufferAfterAForwardSeekCoversASlowdownAfterStart() throws {
        let slowedChunkIndex = 4
        let deliveries = Self.deliveries(for: Self.mediumText) { chunkIndex in
            chunkIndex < slowedChunkIndex ? Self.cool : Self.hot
        }
        let probe = makeCoordinator(synthesisKeepsSpeedInBackground: true)
        let startIndex = try #require(Self.deliver(deliveries, to: probe, untilAfterStart: 0))
        probe.stop(emitCallback: false)
        let firstSlowIndex = try #require(deliveries.firstIndex { $0.frame.chunkIndex == slowedChunkIndex })
        #expect(startIndex < firstSlowIndex)

        for seekIndex in firstSlowIndex..<(deliveries.count - 1) {
            let coordinator = makeCoordinator(synthesisKeepsSpeedInBackground: true)
            _ = Self.deliver(deliveries, to: coordinator, untilAfterStart: seekIndex - startIndex)
            let startLead = max(coordinator.activeRequiredStartSampleCount, coordinator.activeSilentStartSampleCount)

            #expect(coordinator.liveSeekRequiredRunwaySampleCount > startLead)
            #expect(coordinator.seekLivePlayback(toSampleOffset: .max))
            let bufferedSampleCount = coordinator.queuedSampleCount
            coordinator.stop(emitCallback: false)

            // Playing on from the seek, every later delivery arrives before playback reaches it.
            var deliveredSampleCount = bufferedSampleCount
            for delivery in deliveries[(seekIndex + 1)...] {
                let playedSeconds = delivery.time - deliveries[seekIndex].time
                let deliveredSeconds = Double(deliveredSampleCount) / SimulatedSynthesisTimeline.sampleRate
                #expect(deliveredSeconds - playedSeconds >= 0)
                deliveredSampleCount += delivery.frame.sampleCount
            }
        }
    }

    @Test func bufferAfterAForwardSeekCoversASlowdownPartwayThroughAChunk() throws {
        let slowedChunkIndex = 4
        let slowedGeneration = Costs(
            prefillSecondsPerStep: Self.cool.prefillSecondsPerStep,
            secondsPerGenerationStep: Self.hot.secondsPerGenerationStep
        )
        let slowedFromStep = SimulatedSynthesisTimeline.steadyBatchStepCount
        let deliveries = SimulatedSynthesisTimeline.deliveries(for: Self.mediumText.enumerated().map { chunkIndex, prefillStepCount in
            var chunk = SimulatedSynthesisChunk(
                prefillStepCount: prefillStepCount,
                generationStepCount: max(1, prefillStepCount * 19 / 10),
                prefillSecondsPerStep: Self.cool.prefillSecondsPerStep,
                secondsPerGenerationStep: chunkIndex < slowedChunkIndex
                    ? Self.cool.secondsPerGenerationStep
                    : slowedGeneration.secondsPerGenerationStep
            )
            if chunkIndex == slowedChunkIndex {
                chunk.secondsPerGenerationStep = Self.cool.secondsPerGenerationStep
                chunk.slowdown = SimulatedGenerationSlowdown(
                    fromStep: slowedFromStep,
                    secondsPerGenerationStep: slowedGeneration.secondsPerGenerationStep
                )
            }
            return chunk
        })
        let probe = makeCoordinator(synthesisKeepsSpeedInBackground: true)
        let startIndex = try #require(Self.deliver(deliveries, to: probe, untilAfterStart: 0))
        probe.stop(emitCallback: false)
        let firstSlowedChunkIndex = try #require(deliveries.firstIndex { $0.frame.chunkIndex == slowedChunkIndex })
        // The chunk's first batch runs at the earlier pace; its second batch is the first slowed one.
        let firstSlowedBatchIndex = firstSlowedChunkIndex + 1
        #expect(startIndex < firstSlowedChunkIndex)

        for seekIndex in firstSlowedBatchIndex..<(deliveries.count - 1) {
            let coordinator = makeCoordinator(synthesisKeepsSpeedInBackground: true)
            _ = Self.deliver(deliveries, to: coordinator, untilAfterStart: seekIndex - startIndex)
            let startLead = max(coordinator.activeRequiredStartSampleCount, coordinator.activeSilentStartSampleCount)

            #expect(coordinator.liveSeekRequiredRunwaySampleCount > startLead)
            #expect(coordinator.seekLivePlayback(toSampleOffset: .max))
            let bufferedSampleCount = coordinator.queuedSampleCount
            coordinator.stop(emitCallback: false)

            // Playing on from the seek, every later delivery arrives before playback reaches it.
            var deliveredSampleCount = bufferedSampleCount
            for delivery in deliveries[(seekIndex + 1)...] {
                let playedSeconds = delivery.time - deliveries[seekIndex].time
                let deliveredSeconds = Double(deliveredSampleCount) / SimulatedSynthesisTimeline.sampleRate
                #expect(deliveredSeconds - playedSeconds >= 0)
                deliveredSampleCount += delivery.frame.sampleCount
            }
        }
    }

    // MARK: - Playback state across a seek

    @Test func seekWhilePausedStaysPaused() throws {
        let deliveries = Self.deliveries(for: Self.mediumText, costs: Self.cool)
        let coordinator = makeCoordinator(synthesisKeepsSpeedInBackground: true)
        _ = try #require(Self.deliver(deliveries, to: coordinator, untilAfterStart: 20))
        coordinator.overrideIsPlayerNodePlaying = true
        coordinator.pause()
        #expect(coordinator.isPaused)

        let target = coordinator.liveSeekableEndSampleOffset / 2
        #expect(coordinator.seekLivePlayback(toSampleOffset: target))

        #expect(coordinator.isPaused)
        #expect(coordinator.canResumePlayback)
        #expect(coordinator.currentPlaybackSampleOffset == target)
        #expect(coordinator.isBackgroundSafeState)
        coordinator.stop(emitCallback: false)
    }

    @Test func framesArrivingAfterASeekPlayOnAfterTheNewPosition() throws {
        let deliveries = Self.deliveries(for: Self.mediumText, costs: Self.cool)
        let coordinator = makeCoordinator(synthesisKeepsSpeedInBackground: true)
        let startIndex = try #require(Self.deliver(deliveries, to: coordinator, untilAfterStart: 10))
        let target = coordinator.liveSeekableEndSampleOffset / 2
        #expect(coordinator.seekLivePlayback(toSampleOffset: target))
        let generatedAtSeek = coordinator.activePlaybackSamples.count

        let laterDeliveries = deliveries[(startIndex + 11)..<(startIndex + 21)]
        for delivery in laterDeliveries {
            coordinator.schedule(delivery.frame)
        }
        let laterSampleCount = laterDeliveries.reduce(0) { $0 + $1.frame.sampleCount }
        let generatedSampleCount = coordinator.activePlaybackSamples.count

        #expect(generatedSampleCount == generatedAtSeek + laterSampleCount)
        #expect(coordinator.currentPlaybackSampleOffset == target)
        #expect(coordinator.totalScheduledSampleCount == generatedSampleCount)
        #expect(coordinator.queuedSampleCount == generatedSampleCount - target)

        // The audio that arrived after the seek is part of what a later seek can reach.
        let laterTarget = generatedAtSeek + laterSampleCount / 2
        if laterTarget <= coordinator.liveSeekableEndSampleOffset {
            #expect(coordinator.seekLivePlayback(toSampleOffset: laterTarget))
            #expect(coordinator.currentPlaybackSampleOffset == laterTarget)
            #expect(coordinator.queuedSampleCount == generatedSampleCount - laterTarget)
        }
        coordinator.stop(emitCallback: false)
    }

    // MARK: - Where live seek does not apply

    @Test func inAppSynthesisRefusesLiveSeek() throws {
        let deliveries = Self.deliveries(for: Self.mediumText, costs: Self.cool)
        let coordinator = makeCoordinator(synthesisKeepsSpeedInBackground: false)
        _ = try #require(Self.deliver(deliveries, to: coordinator, untilAfterStart: 10))
        let queuedSampleCount = coordinator.queuedSampleCount
        let playbackSampleOffset = coordinator.currentPlaybackSampleOffset

        #expect(coordinator.supportsLiveSeek == false)
        #expect(coordinator.liveSeekTimeline == nil)
        #expect(coordinator.seekLivePlayback(toSampleOffset: 0) == false)
        #expect(coordinator.queuedSampleCount == queuedSampleCount)
        #expect(coordinator.currentPlaybackSampleOffset == playbackSampleOffset)
        coordinator.stop(emitCallback: false)
    }

    @Test func replayKeepsItsOwnSeek() {
        let coordinator = makeCoordinator(synthesisKeepsSpeedInBackground: true)
        let samples = [Float](repeating: 0, count: 48_000)
        coordinator.restorePausedReplay(samples: samples, pausedSampleOffset: 12_000)

        #expect(coordinator.supportsLiveSeek == false)
        #expect(coordinator.seekLivePlayback(toSampleOffset: 0) == false)
        #expect(coordinator.currentPlaybackSampleOffset == 12_000)
        #expect(coordinator.replayPausedSampleOffsetSnapshot() == 12_000)

        coordinator.restorePausedReplay(samples: samples, pausedSampleOffset: 36_000)
        #expect(coordinator.currentPlaybackSampleOffset == 36_000)
        coordinator.stop(emitCallback: false)
    }

    // MARK: - Simulation

    private func makeCoordinator(synthesisKeepsSpeedInBackground: Bool) -> TTSPlaybackCoordinator {
        let coordinator = TTSPlaybackCoordinator(audioSession: LiveSeekStubAudioSession())
        coordinator.configureAudioGraphIfNeeded()
        coordinator.synthesisKeepsSpeedInBackground = synthesisKeepsSpeedInBackground
        coordinator.hasObservedBackgroundSafeCompute = synthesisKeepsSpeedInBackground
        return coordinator
    }

    /// Delivers frames until playback starts and then `extraDeliveryCount` more, returning the
    /// index of the delivery playback started on.
    private static func deliver(
        _ deliveries: [SimulatedSynthesisDelivery],
        to coordinator: TTSPlaybackCoordinator,
        untilAfterStart extraDeliveryCount: Int
    ) -> Int? {
        var startIndex: Int?
        for (index, delivery) in deliveries.enumerated() {
            if let startIndex, index > startIndex + extraDeliveryCount { break }
            coordinator.schedule(delivery.frame)
            if startIndex == nil, coordinator.didStartPlayback {
                startIndex = index
            }
        }
        return startIndex
    }

    private static func deliveries(
        for prefillStepCounts: [Int],
        costs: Costs
    ) -> [SimulatedSynthesisDelivery] {
        deliveries(for: prefillStepCounts) { _ in costs }
    }

    /// Deliveries whose chunks each run at the costs given for their index.
    private static func deliveries(
        for prefillStepCounts: [Int],
        costsForChunk: (Int) -> Costs
    ) -> [SimulatedSynthesisDelivery] {
        SimulatedSynthesisTimeline.deliveries(for: prefillStepCounts.enumerated().map { chunkIndex, prefillStepCount in
            let costs = costsForChunk(chunkIndex)
            return SimulatedSynthesisChunk(
                prefillStepCount: prefillStepCount,
                generationStepCount: max(1, prefillStepCount * 19 / 10),
                prefillSecondsPerStep: costs.prefillSecondsPerStep,
                secondsPerGenerationStep: costs.secondsPerGenerationStep
            )
        })
    }
}

private final class LiveSeekStubAudioSession: TTSPlaybackAudioSessionControlling {
    var currentOutputPortTypes: [AVAudioSession.Port] = []
    let ioBufferDuration: TimeInterval = 0

    func setCategory(
        _ category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        policy: AVAudioSession.RouteSharingPolicy,
        options: AVAudioSession.CategoryOptions
    ) throws {}

    func setCategory(
        _ category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        options: AVAudioSession.CategoryOptions
    ) throws {}

    func overrideOutputAudioPort(_ portOverride: AVAudioSession.PortOverride) throws {}

    func setAllowHapticsAndSystemSoundsDuringRecording(_ inValue: Bool) throws {}

    func setActive(_ active: Bool, options: AVAudioSession.SetActiveOptions) throws {}
}
