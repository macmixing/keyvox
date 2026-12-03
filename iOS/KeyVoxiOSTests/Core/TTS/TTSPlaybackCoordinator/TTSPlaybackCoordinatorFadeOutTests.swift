import AVFoundation
import KeyVoxTTS
import Testing
@testable import KeyVox_iOS

/// Pauses and stops playback that fades out first, and checks that whatever comes in while the
/// fade still plays ends up where it should.
@MainActor
struct TTSPlaybackCoordinatorFadeOutTests {
    private static let stepCounts = [24, 60, 64, 40, 52, 64, 30, 58, 64]
    private static let runningPlayerSampleTime: AVAudioFramePosition = 24_000

    // MARK: - Stop

    @Test func aStopIsStoppedAtOnceWhileItsAudioFadesOut() async throws {
        let coordinator = try makeRunningCoordinator(synthesisKeepsSpeedInBackground: true)

        coordinator.stopFadingOut()

        #expect(coordinator.pendingFadeOutCompletion != nil)
        #expect(coordinator.didStartPlayback == false)
        #expect(coordinator.queuedSampleCount == 0)
        await coordinator.pendingFadeOutTask?.value
        #expect(coordinator.pendingFadeOutCompletion == nil)
        #expect(coordinator.isFadingOut == false)
    }

    @Test func playbackStartedDuringAStopFadeIsLeftAlone() async throws {
        let deliveries = Self.deliveries()
        let coordinator = try makeRunningCoordinator(synthesisKeepsSpeedInBackground: true, deliveries: deliveries)
        coordinator.stopFadingOut()
        let fadeOutTask = try #require(coordinator.pendingFadeOutTask)

        // A new playback begins by stopping the one before it, which halts the fade at once.
        coordinator.stop(emitCallback: false)
        #expect(coordinator.pendingFadeOutCompletion == nil)
        coordinator.overrideRunningPlayerSampleTime = nil
        coordinator.hasObservedBackgroundSafeCompute = true
        _ = try #require(Self.deliver(deliveries, to: coordinator, untilAfterStart: 5))
        let sessionID = coordinator.playbackSessionID
        let queuedSampleCount = coordinator.queuedSampleCount

        await fadeOutTask.value
        try await Task.sleep(for: .milliseconds(Self.fadeOutMilliseconds * 2))

        #expect(coordinator.playbackSessionID == sessionID)
        #expect(coordinator.didStartPlayback)
        #expect(coordinator.queuedSampleCount == queuedSampleCount)
        coordinator.stop(emitCallback: false)
    }

    @Test func aSeekDuringAStopFadeIsRefused() async throws {
        let coordinator = try makeRunningCoordinator(synthesisKeepsSpeedInBackground: true)
        coordinator.stopFadingOut()

        #expect(coordinator.seekLivePlayback(toSampleOffset: 0) == false)

        #expect(coordinator.pendingFadeOutCompletion != nil)
        #expect(coordinator.queuedSampleCount == 0)
        await coordinator.pendingFadeOutTask?.value
        #expect(coordinator.didStartPlayback == false)
    }

    @Test func aStopCallsOffAReplayWaitingForTheFade() async throws {
        let coordinator = try makeRunningCoordinator(synthesisKeepsSpeedInBackground: true)
        coordinator.restoreReplayablePlayback(samples: [Float](repeating: 0, count: 48_000))
        coordinator.stopFadingOut()

        let replay = Task { await coordinator.replayLastPlayback() }
        try await Self.wait { coordinator.replayAwaitingFadeOutID != nil }
        coordinator.stop()
        await replay.value

        #expect(coordinator.isReplayingCachedPlayback == false)
        #expect(coordinator.didStartPlayback == false)
    }

    // MARK: - Pause

    @Test func aPauseHoldsTheSampleItsFadeBeganAt() async throws {
        let coordinator = try makeRunningCoordinator(synthesisKeepsSpeedInBackground: true)

        coordinator.pause()

        #expect(coordinator.isPaused)
        #expect(coordinator.pendingFadeOutCompletion != nil)
        let pausedSampleOffset = coordinator.liveSeekBaseSampleOffset
        #expect(pausedSampleOffset == Int(Self.runningPlayerSampleTime) + coordinator.seekHandoverLeadSampleCount)
        await coordinator.pendingFadeOutTask?.value
        #expect(coordinator.isPaused)
        #expect(coordinator.canResumePlayback)
        #expect(coordinator.currentPlaybackSampleOffset == pausedSampleOffset)
        #expect(coordinator.queuedSampleCount == coordinator.activePlaybackSamples.count - pausedSampleOffset)
        coordinator.stop(emitCallback: false)
    }

    @Test func aStopAfterAPauseLeavesNothingForTheNextPlayback() async throws {
        let coordinator = try makeRunningCoordinator(synthesisKeepsSpeedInBackground: true)
        coordinator.pause()
        await coordinator.pendingFadeOutTask?.value
        #expect(coordinator.queuedSampleCount > 0)
        // Stands in for the audio the paused player node holds to resume with.
        let heldAudio = HeldAudioConsumption()
        let heldBuffer = try #require(coordinator.makeBuffer(from: [Float](repeating: 0, count: 480)))
        coordinator.playerNode.scheduleBuffer(heldBuffer) { heldAudio.markConsumed() }

        coordinator.stopFadingOut()

        for _ in 0..<100 where heldAudio.isConsumed == false {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(heldAudio.isConsumed)
        #expect(coordinator.didStartPlayback == false)
    }

    @Test func aPauseDuringAResumeWaitingForTheFadeWins() async throws {
        let coordinator = try makeRunningCoordinator(synthesisKeepsSpeedInBackground: false)
        var resumedCount = 0
        coordinator.onPlaybackResumed = { resumedCount += 1 }
        coordinator.pause()

        let resume = Task { await coordinator.resume() }
        try await Self.wait { coordinator.isResumeAwaitingFadeOut }
        #expect(coordinator.canPausePlayback)
        coordinator.pause()
        await resume.value

        #expect(coordinator.isPaused)
        #expect(coordinator.isResumeAwaitingFadeOut == false)
        #expect(resumedCount == 0)
        #expect(coordinator.playerNode.isPlaying == false)
        coordinator.stop(emitCallback: false)
    }

    @Test func aStopDuringAResumeWaitingForTheFadeWins() async throws {
        let coordinator = try makeRunningCoordinator(synthesisKeepsSpeedInBackground: true)
        var resumedCount = 0
        coordinator.onPlaybackResumed = { resumedCount += 1 }
        coordinator.pause()

        let resume = Task { await coordinator.resume() }
        try await Self.wait { coordinator.isResumeAwaitingFadeOut }
        coordinator.stop()
        await resume.value

        #expect(coordinator.didStartPlayback == false)
        #expect(resumedCount == 0)
    }

    @Test func theInAppSynthesisPauseKeepsEverythingAheadQueuedAndReportsIt() async throws {
        let deliveries = Self.deliveries()
        let coordinator = try makeRunningCoordinator(synthesisKeepsSpeedInBackground: false, deliveries: deliveries)
        var reportedSafety: [Bool] = []
        coordinator.onBackgroundSafetyChanged = { _, isSafe in reportedSafety.append(isSafe) }

        coordinator.pause()
        let pausedSampleOffset = coordinator.liveSeekBaseSampleOffset
        // A frame arrives while the pause still fades out.
        let generatedBeforeFrame = coordinator.activePlaybackSamples.count
        let lateFrame = try #require(deliveries.last { $0.frame.sampleCount > 0 }?.frame)
        coordinator.schedule(lateFrame)
        #expect(coordinator.activePlaybackSamples.count == generatedBeforeFrame + lateFrame.sampleCount)
        let reportCountBeforeHalt = reportedSafety.count
        await coordinator.pendingFadeOutTask?.value

        #expect(coordinator.isPaused)
        #expect(coordinator.queuedSampleCount == coordinator.activePlaybackSamples.count - pausedSampleOffset)
        #expect(coordinator.currentPlaybackSampleOffset == pausedSampleOffset)
        // The halt publishes the safety the queue it leaves gives.
        #expect(reportedSafety.count > reportCountBeforeHalt)
        #expect(reportedSafety.last == coordinator.isBackgroundSafeState)
        coordinator.stop(emitCallback: false)
    }

    // MARK: - Helpers

    private static let renderPeriodSeconds = 0.02
    private static var fadeOutMilliseconds: Int {
        let sampleRate = SimulatedSynthesisTimeline.sampleRate
        let lead = TTSSeekTransition.handoverLeadSampleCount(sampleRate: sampleRate, renderPeriodSeconds: renderPeriodSeconds)
        let seconds = TTSSeekTransition.fadeOutPlayedSeconds(
            sampleCountUntilSilence: lead + TTSSeekTransition.sampleCount(sampleRate: sampleRate),
            sampleRate: sampleRate,
            renderPeriodSeconds: renderPeriodSeconds
        )
        return Int((seconds * 1_000).rounded(.up))
    }

    /// A coordinator whose playback has started and counts as running, so it fades out.
    private func makeRunningCoordinator(
        synthesisKeepsSpeedInBackground: Bool,
        deliveries: [SimulatedSynthesisDelivery]? = nil
    ) throws -> TTSPlaybackCoordinator {
        let deliveries = deliveries ?? Self.deliveries()
        let coordinator = TTSPlaybackCoordinator(audioSession: FadeOutStubAudioSession(ioBufferDuration: Self.renderPeriodSeconds))
        coordinator.configureAudioGraphIfNeeded()
        coordinator.synthesisKeepsSpeedInBackground = synthesisKeepsSpeedInBackground
        coordinator.hasObservedBackgroundSafeCompute = synthesisKeepsSpeedInBackground
        _ = try #require(Self.deliver(deliveries, to: coordinator, untilAfterStart: 20))
        coordinator.overrideIsPlayerNodePlaying = true
        coordinator.overrideRunningPlayerSampleTime = Self.runningPlayerSampleTime
        return coordinator
    }

    private static func wait(until condition: () -> Bool) async throws {
        for _ in 0..<1_000 where condition() == false {
            await Task.yield()
        }
        try #require(condition())
    }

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

    private static func deliveries() -> [SimulatedSynthesisDelivery] {
        SimulatedSynthesisTimeline.deliveries(for: stepCounts.map { prefillStepCount in
            SimulatedSynthesisChunk(
                prefillStepCount: prefillStepCount,
                generationStepCount: max(1, prefillStepCount * 19 / 10),
                prefillSecondsPerStep: 0.005,
                secondsPerGenerationStep: 0.024
            )
        })
    }
}

/// Set once the player node lets go of a buffer, from the thread it reports that on.
private final class HeldAudioConsumption: @unchecked Sendable {
    private let lock = NSLock()
    private var consumed = false

    var isConsumed: Bool {
        lock.lock()
        defer { lock.unlock() }
        return consumed
    }

    func markConsumed() {
        lock.lock()
        consumed = true
        lock.unlock()
    }
}

private final class FadeOutStubAudioSession: TTSPlaybackAudioSessionControlling {
    var currentOutputPortTypes: [AVAudioSession.Port] = []
    let ioBufferDuration: TimeInterval

    init(ioBufferDuration: TimeInterval) {
        self.ioBufferDuration = ioBufferDuration
    }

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
