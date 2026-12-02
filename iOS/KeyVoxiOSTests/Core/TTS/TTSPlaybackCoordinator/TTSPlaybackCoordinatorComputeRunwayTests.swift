import AVFoundation
import KeyVoxTTS
import Testing
@testable import KeyVox_iOS

/// Plays simulated synthesis timelines through the coordinator and checks where playback starts
/// and that the audio delivered always stays ahead of the audio played.
@MainActor
struct TTSPlaybackCoordinatorComputeRunwayTests {
    private struct Costs {
        let prefillSecondsPerStep: Double
        let secondsPerGenerationStep: Double

        /// About three times faster than playback.
        static let cool = Costs(prefillSecondsPerStep: 0.005, secondsPerGenerationStep: 0.024)
        /// Barely faster than playback.
        static let hot = Costs(prefillSecondsPerStep: 0.018, secondsPerGenerationStep: 0.055)
        /// Slower than playback.
        static let slowerThanPlayback = Costs(prefillSecondsPerStep: 0.02, secondsPerGenerationStep: 0.1)
    }

    private struct Playback {
        let startDeliveryIndex: Int?
        let startTime: Double?
        let safeToLeaveTime: Double?
        let startRunwaySampleCount: Int
        /// The least audio left unplayed when a delivery arrived, over every delivery after the start.
        let smallestBufferSeconds: Double
    }

    private static let shortText = [18]
    private static let mediumText = [24, 60, 64, 40, 52, 64, 30, 58, 64, 44, 61, 36, 64]
    private static let veryLongText = (0..<70).map { 20 + ($0 * 37) % 45 }
    private static let longFirstChunkText = [96, 40, 64, 30]
    private static let shortestThenLongestChunkText = [3, 96, 5, 96, 20]
    private static let shortThenLongestChunkText = [10, 96, 12, 96, 20]
    private static let evenChunkText = [Int](repeating: 48, count: 10)
    private static let allTexts = [
        shortText, mediumText, veryLongText, longFirstChunkText, shortestThenLongestChunkText,
        shortThenLongestChunkText, evenChunkText,
    ]

    // MARK: - The buffer never runs dry

    @Test func bufferNeverRunsDryAtSteadyCosts() {
        for costs in [Costs.cool, .hot] {
            for text in Self.allTexts {
                let chunks = Self.chunks(for: text, costs: costs)
                #expect(Self.everyChunkKeepsUpWithPlayback(chunks))
                for fastModeEnabled in [false, true] {
                    let playback = play(chunks, fastModeEnabled: fastModeEnabled)
                    #expect(playback.startTime != nil)
                    #expect(playback.smallestBufferSeconds >= 0)
                }
            }
        }
    }

    @Test func bufferNeverRunsDryWhenLaterChunksCostNoMoreThanTheMeasuredOnes() {
        for costs in [Costs.cool, .hot] {
            for text in Self.allTexts {
                let chunks = Self.chunks(for: text, costs: costs, variesAfterFirstChunk: true)
                #expect(Self.everyChunkKeepsUpWithPlayback(chunks))
                for fastModeEnabled in [false, true] {
                    let playback = play(chunks, fastModeEnabled: fastModeEnabled)
                    #expect(playback.smallestBufferSeconds >= 0)
                }
            }
        }
    }

    @Test func bufferNeverRunsDryWhenSynthesisIsSlowerThanPlayback() {
        for text in [Self.shortText, Self.evenChunkText] {
            let chunks = Self.chunks(for: text, costs: .slowerThanPlayback)
            #expect(Self.everyChunkKeepsUpWithPlayback(chunks) == false)
            for fastModeEnabled in [false, true] {
                let playback = play(chunks, fastModeEnabled: fastModeEnabled)
                #expect(playback.startTime != nil)
                #expect(playback.smallestBufferSeconds >= 0)
            }
        }
    }

    @Test func startHoldsTheLongestWaitTheMeasuredCostsAllow() throws {
        for costs in [Costs.cool, .hot] {
            let chunks = Self.chunks(for: Self.mediumText, costs: costs)
            let deliveries = SimulatedSynthesisTimeline.deliveries(for: chunks, fastModeEnabled: true)
            let playback = play(chunks, fastModeEnabled: true)
            let startIndex = try #require(playback.startDeliveryIndex)
            let bufferedSampleCount = deliveries[...startIndex].reduce(0) { $0 + $1.frame.sampleCount }
            let longestLaterPrefillSeconds = Double(chunks.dropFirst().map(\.prefillStepCount).max()!)
                * costs.prefillSecondsPerStep
            let longestGenerationSeconds = Double(SimulatedSynthesisTimeline.maximumGenerationStepCountBetweenBatches)
                * costs.secondsPerGenerationStep
            let longestWaitSampleCount = Int(
                ((longestLaterPrefillSeconds + longestGenerationSeconds) * SimulatedSynthesisTimeline.sampleRate)
                    .rounded(.up)
            )

            // The measured costs are the simulated ones to within rounding.
            #expect(playback.startRunwaySampleCount >= longestWaitSampleCount - 1)
            #expect(bufferedSampleCount >= playback.startRunwaySampleCount)
        }
    }

    @Test func framesWithoutComputeStartOnlyOnceTheStreamIsComplete() {
        for fastModeEnabled in [false, true] {
            let chunks = Self.chunks(for: Self.mediumText, costs: .cool)
            let deliveries = SimulatedSynthesisTimeline.deliveries(
                for: chunks,
                fastModeEnabled: fastModeEnabled,
                reportsCompute: false
            )
            let playback = play(deliveries, fastModeEnabled: fastModeEnabled, synthesisKeepsSpeedInBackground: true)

            #expect(playback.startDeliveryIndex == deliveries.count - 1)
        }
    }

    // MARK: - Fast Mode against Normal Mode

    @Test func fastModeNeverStartsOrBecomesSafeToLeaveLaterThanNormalModeStarts() throws {
        for costs in [Costs.cool, .hot, .slowerThanPlayback] {
            for variesAfterFirstChunk in [false, true] {
                for text in Self.allTexts {
                    let chunks = Self.chunks(for: text, costs: costs, variesAfterFirstChunk: variesAfterFirstChunk)
                    let normal = play(chunks, fastModeEnabled: false)
                    let fast = play(chunks, fastModeEnabled: true)
                    let normalStartTime = try #require(normal.startTime)
                    let fastStartTime = try #require(fast.startTime)
                    let fastSafeToLeaveTime = try #require(fast.safeToLeaveTime)

                    #expect(fastStartTime <= normalStartTime)
                    #expect(fastSafeToLeaveTime <= normalStartTime)
                }
            }
        }
    }

    @Test func fastModeStartsWellBeforeNormalModeOnTextOfAnyLength() throws {
        for costs in [Costs.cool, .hot] {
            for text in [Self.mediumText, Self.veryLongText, Self.longFirstChunkText] {
                let chunks = Self.chunks(for: text, costs: costs)
                let normalStartTime = try #require(play(chunks, fastModeEnabled: false).startTime)
                let fastStartTime = try #require(play(chunks, fastModeEnabled: true).startTime)

                #expect(fastStartTime < normalStartTime)
            }
        }
    }

    @Test func startDoesNotComeLaterAsTheTextGetsLonger() throws {
        for costs in [Costs.cool, .hot] {
            for fastModeEnabled in [false, true] {
                let mediumStartTime = try #require(
                    play(Self.chunks(for: Self.mediumText, costs: costs), fastModeEnabled: fastModeEnabled).startTime
                )
                let longText = Self.mediumText + Self.veryLongText
                let longStartTime = try #require(
                    play(Self.chunks(for: longText, costs: costs), fastModeEnabled: fastModeEnabled).startTime
                )

                #expect(longStartTime == mediumStartTime)
            }
        }
    }

    // MARK: - The in-app synthesis

    @Test func inAppSynthesisStartsWhereItDidWhateverComputeItsFramesReport() {
        for text in [Self.shortText, Self.mediumText, Self.longFirstChunkText] {
            let chunks = Self.chunks(for: text, costs: .cool)
            for fastModeEnabled in [false, true] {
                let reporting = SimulatedSynthesisTimeline.deliveries(for: chunks, fastModeEnabled: fastModeEnabled)
                let silent = SimulatedSynthesisTimeline.deliveries(
                    for: chunks,
                    fastModeEnabled: fastModeEnabled,
                    reportsCompute: false
                )
                let withCompute = play(reporting, fastModeEnabled: fastModeEnabled, synthesisKeepsSpeedInBackground: false)
                let withoutCompute = play(silent, fastModeEnabled: fastModeEnabled, synthesisKeepsSpeedInBackground: false)

                #expect(withCompute.startDeliveryIndex == withoutCompute.startDeliveryIndex)
                #expect(withCompute.startRunwaySampleCount == withoutCompute.startRunwaySampleCount)
                #expect(withCompute.startRunwaySampleCount == Self.inAppStartRunwaySampleCount(
                    for: reporting,
                    through: withCompute.startDeliveryIndex,
                    fastModeEnabled: fastModeEnabled
                ))
            }
        }
    }

    @Test func inAppFastModeIsNotSafeToLeaveJustBecausePlaybackStarted() {
        let chunks = Self.chunks(for: Self.mediumText, costs: .cool)
        let deliveries = SimulatedSynthesisTimeline.deliveries(for: chunks, fastModeEnabled: true)
        let playback = play(deliveries, fastModeEnabled: true, synthesisKeepsSpeedInBackground: false)

        #expect(playback.startTime != nil)
        #expect(playback.safeToLeaveTime == nil)
    }

    @Test func playbackStopsBeingSafeToLeaveWhenTheSynthesisLosesItsBackgroundSpeed() {
        let chunks = Self.chunks(for: Self.mediumText, costs: .cool)
        let deliveries = SimulatedSynthesisTimeline.deliveries(for: chunks, fastModeEnabled: true)
        let coordinator = TTSPlaybackCoordinator(audioSession: ComputeRunwayStubAudioSession())
        coordinator.configureAudioGraphIfNeeded()
        coordinator.fastModeEnabled = true
        coordinator.synthesisKeepsSpeedInBackground = true
        coordinator.hasObservedFastModeBackgroundSafeCompute = true
        for delivery in deliveries where coordinator.didStartPlayback == false {
            coordinator.schedule(delivery.frame)
        }
        #expect(coordinator.canContinueBackgroundPlaybackInFastMode)

        coordinator.handleSynthesisLostBackgroundSpeed()

        #expect(coordinator.synthesisKeepsSpeedInBackground == false)
        #expect(coordinator.canContinueBackgroundPlaybackInFastMode == false)
        #expect(coordinator.fastModeBackgroundSafetyProgress < 1)
        coordinator.stop(emitCallback: false)
    }

    // MARK: - Simulation

    private func play(_ chunks: [SimulatedSynthesisChunk], fastModeEnabled: Bool) -> Playback {
        play(
            SimulatedSynthesisTimeline.deliveries(for: chunks, fastModeEnabled: fastModeEnabled),
            fastModeEnabled: fastModeEnabled,
            synthesisKeepsSpeedInBackground: true
        )
    }

    private func play(
        _ deliveries: [SimulatedSynthesisDelivery],
        fastModeEnabled: Bool,
        synthesisKeepsSpeedInBackground: Bool
    ) -> Playback {
        let coordinator = TTSPlaybackCoordinator(audioSession: ComputeRunwayStubAudioSession())
        coordinator.configureAudioGraphIfNeeded()
        coordinator.fastModeEnabled = fastModeEnabled
        coordinator.synthesisKeepsSpeedInBackground = synthesisKeepsSpeedInBackground
        coordinator.hasObservedFastModeBackgroundSafeCompute = synthesisKeepsSpeedInBackground

        var startDeliveryIndex: Int?
        var safeToLeaveTime: Double?
        var startRunwaySampleCount = 0
        var deliveredSampleCount = 0
        var smallestBufferSeconds = Double.infinity

        for (index, delivery) in deliveries.enumerated() {
            if let startDeliveryIndex {
                let playedSeconds = delivery.time - deliveries[startDeliveryIndex].time
                let deliveredSeconds = Double(deliveredSampleCount) / SimulatedSynthesisTimeline.sampleRate
                smallestBufferSeconds = min(smallestBufferSeconds, deliveredSeconds - playedSeconds)
            }

            coordinator.schedule(delivery.frame)
            deliveredSampleCount += delivery.frame.sampleCount

            if startDeliveryIndex == nil, coordinator.didStartPlayback {
                startDeliveryIndex = index
                startRunwaySampleCount = coordinator.activeSilentStartSampleCount
            }
            if safeToLeaveTime == nil, coordinator.canContinueBackgroundPlaybackInFastMode {
                safeToLeaveTime = delivery.time
            }
        }

        coordinator.stop(emitCallback: false)
        return Playback(
            startDeliveryIndex: startDeliveryIndex,
            startTime: startDeliveryIndex.map { deliveries[$0].time },
            safeToLeaveTime: safeToLeaveTime,
            startRunwaySampleCount: startRunwaySampleCount,
            smallestBufferSeconds: smallestBufferSeconds
        )
    }

    /// A chunk per entry, sized by its text prefill steps. Later chunks, when they vary, cost
    /// between half and all of what the first chunk costs per step.
    private static func chunks(
        for prefillStepCounts: [Int],
        costs: Costs,
        variesAfterFirstChunk: Bool = false
    ) -> [SimulatedSynthesisChunk] {
        prefillStepCounts.enumerated().map { index, prefillStepCount in
            let share = variesAfterFirstChunk && index > 0
                ? 0.5 + Double((index * 7_919) % 50) / 100
                : 1
            return SimulatedSynthesisChunk(
                prefillStepCount: prefillStepCount,
                generationStepCount: max(1, prefillStepCount * 19 / 10),
                prefillSecondsPerStep: costs.prefillSecondsPerStep * share,
                secondsPerGenerationStep: costs.secondsPerGenerationStep * share
            )
        }
    }

    private static func everyChunkKeepsUpWithPlayback(_ chunks: [SimulatedSynthesisChunk]) -> Bool {
        chunks.allSatisfy { chunk in
            let audioSeconds = Double(chunk.generationStepCount * SimulatedSynthesisTimeline.samplesPerStep)
                / SimulatedSynthesisTimeline.sampleRate
            let computeSeconds = Double(chunk.prefillStepCount) * chunk.prefillSecondsPerStep
                + Double(chunk.generationStepCount + 1) * chunk.secondsPerGenerationStep
            return audioSeconds >= computeSeconds
        }
    }

    /// What the in-app rule asks playback to hold before starting: the most it asked for over the
    /// deliveries up to the start.
    private static func inAppStartRunwaySampleCount(
        for deliveries: [SimulatedSynthesisDelivery],
        through startDeliveryIndex: Int?,
        fastModeEnabled: Bool
    ) -> Int {
        let sampleRate = SimulatedSynthesisTimeline.sampleRate
        return deliveries[...(startDeliveryIndex ?? deliveries.count - 1)].map { delivery in
            let frame = delivery.frame
            guard fastModeEnabled == false else {
                return TTSPlaybackCoordinatorBufferingPolicy.fastModeStartupBufferedSampleCount(
                    sampleRate: sampleRate,
                    chunkCount: frame.chunkCount,
                    remainingEstimatedSamples: frame.estimatedRemainingSampleCount
                )
            }
            return TTSPlaybackCoordinatorBufferingPolicy.normalModeBufferedSampleCount(
                sampleRate: sampleRate,
                chunkCount: frame.chunkCount,
                remainingEstimatedSamples: frame.estimatedRemainingSampleCount,
                requiredStartSamples: TTSPlaybackCoordinatorBufferingPolicy.normalModeRequiredStartSampleCount(
                    sampleRate: sampleRate,
                    chunkCount: frame.chunkCount
                ),
                minimumCoverageSeconds: TTSPlaybackCoordinatorBufferingPolicy.returnToHostRunwaySeconds,
                realtimeFactor: TTSPlaybackCoordinatorBufferingPolicy.backgroundRealtimeFactor(for: frame.chunkCount),
                remainingWorkSafetyMarginSeconds: TTSPlaybackCoordinatorBufferingPolicy.remainingWorkSafetyMarginSeconds,
                allowFullRemainingDeficit: false
            )
        }.max() ?? 0
    }
}

private final class ComputeRunwayStubAudioSession: TTSPlaybackAudioSessionControlling {
    var currentOutputPortTypes: [AVAudioSession.Port] = []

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
