import AVFoundation
import KeyVoxTTS
import Testing
@testable import KeyVox_iOS

/// Checks how the audio session is turned on and off between one playback and the next, with a
/// session whose activations and deactivations land some time after they are asked for.
@MainActor
struct TTSPlaybackCoordinatorAudioSessionTests {
    // MARK: - Stops

    @Test func aStopDuringAPlaybacksSetupLeavesTheSessionOff() async {
        let audioSession = LateLandingAudioSession()
        let coordinator = Self.makeCoordinator(audioSession)
        audioSession.beforeActivation[1] = { coordinator.stop(emitCallback: false) }

        await coordinator.play(Self.endlessStream())
        await Self.settle(coordinator)

        #expect(audioSession.isActive == false)
        #expect(coordinator.playbackTask == nil)
        #expect(coordinator.audioEngine.isRunning == false)
    }

    @Test func aStopDuringAReplaysSetupLeavesTheSessionOff() async {
        let audioSession = LateLandingAudioSession()
        let coordinator = Self.makeCoordinator(audioSession)
        coordinator.restoreReplayablePlayback(samples: Self.replaySamples)
        audioSession.beforeActivation[1] = { coordinator.stop(emitCallback: false) }

        await coordinator.replayLastPlayback()
        await Self.settle(coordinator)

        #expect(audioSession.isActive == false)
        #expect(coordinator.didStartPlayback == false)
        #expect(coordinator.audioEngine.isRunning == false)
    }

    // MARK: - Newer starts

    @Test func aNewerStartWhileAnOlderOneWaitsIsNeverSilenced() async {
        let audioSession = LateLandingAudioSession()
        let coordinator = Self.makeCoordinator(audioSession)
        var newerStart: Task<Void, Never>?
        // The older start's own stop is still deactivating when the newer one comes in.
        audioSession.beforeDeactivation[1] = {
            newerStart = Task { await coordinator.play(Self.endlessStream()) }
        }

        await coordinator.play(Self.endlessStream())
        await newerStart?.value
        await Self.settle(coordinator)

        #expect(audioSession.isActive)
        #expect(coordinator.audioEngine.isRunning)
        coordinator.stop(emitCallback: false)
        await Self.settle(coordinator)
    }

    @Test func aNewerStartDuringTheOlderOnesSetupIsNeverSilenced() async {
        let audioSession = LateLandingAudioSession()
        let coordinator = Self.makeCoordinator(audioSession)
        var newerStart: Task<Void, Never>?
        // The older start is already deactivating the session as part of setting it up.
        audioSession.beforeDeactivation[2] = {
            newerStart = Task { await coordinator.play(Self.endlessStream()) }
        }

        await coordinator.play(Self.endlessStream())
        await newerStart?.value
        await Self.settle(coordinator)

        #expect(audioSession.isActive)
        #expect(coordinator.audioEngine.isRunning)
        coordinator.stop(emitCallback: false)
        await Self.settle(coordinator)
    }

    @Test func aReplayStartedWhileAPlaybackWaitsIsNeverSilenced() async {
        let audioSession = LateLandingAudioSession()
        let coordinator = Self.makeCoordinator(audioSession)
        coordinator.restoreReplayablePlayback(samples: Self.replaySamples)
        var replay: Task<Void, Never>?
        audioSession.beforeDeactivation[1] = {
            replay = Task { await coordinator.replayLastPlayback() }
        }

        await coordinator.play(Self.endlessStream())
        await replay?.value
        await Self.settle(coordinator)

        #expect(audioSession.isActive)
        #expect(coordinator.isReplayingCachedPlayback)
        #expect(coordinator.audioEngine.isRunning)
        coordinator.stop(emitCallback: false)
        await Self.settle(coordinator)
    }

    @Test func anOlderStartsSetupFailureLeavesTheNewerOneAlone() async {
        let audioSession = LateLandingAudioSession()
        audioSession.failingActivations = [1]
        let coordinator = Self.makeCoordinator(audioSession)
        var failureCount = 0
        coordinator.onPlaybackFailed = { _ in failureCount += 1 }
        var newerStart: Task<Void, Never>?
        // The newer start comes in while the older one's activation, which fails, is under way.
        audioSession.beforeActivation[1] = {
            newerStart = Task { await coordinator.play(Self.endlessStream()) }
        }

        await coordinator.play(Self.endlessStream())
        await newerStart?.value
        await Self.settle(coordinator)

        #expect(failureCount == 0)
        #expect(coordinator.playbackTask != nil)
        #expect(audioSession.isActive)
        #expect(coordinator.audioEngine.isRunning)
        coordinator.stop(emitCallback: false)
        await Self.settle(coordinator)
    }

    // MARK: - Paused hand-off and resume

    @Test func aStopBeforeAPausedHandOffKeepsDictationsSession() async {
        let audioSession = LateLandingAudioSession()
        let coordinator = Self.makeCoordinator(audioSession)
        coordinator.setAudioSessionMode(.playbackWhilePreservingRecording)
        coordinator.configureAudioGraphIfNeeded()
        coordinator.didStartPlayback = true
        coordinator.overrideIsPlayerNodePlaying = true

        // With nothing audibly playing the pause halts at once and queues its hand-off.
        coordinator.pause()
        coordinator.stop(emitCallback: false)
        await Self.settle(coordinator)

        #expect(audioSession.categories.contains(.playback) == false)
        #expect(audioSession.deactivationCount == 0)
        #expect(coordinator.hasHandedOffPausedPlaybackSession == false)
    }

    @Test func aStopWhileAResumesEngineStepWaitsCallsTheResumeOff() async {
        let audioSession = LateLandingAudioSession()
        let coordinator = Self.makeCoordinator(audioSession)
        coordinator.configureAudioGraphIfNeeded()
        coordinator.didStartPlayback = true
        coordinator.isPaused = true
        coordinator.synthesisKeepsSpeedInBackground = true
        var resumedCount = 0
        coordinator.onPlaybackResumed = { resumedCount += 1 }
        // An operation holds the turn after the resume's session setup, so the resume's engine
        // step waits behind it, and a stop comes in while it waits.
        audioSession.beforeActivation[1] = {
            coordinator.enqueueAudioSessionOperation {
                try? await Task.sleep(for: .milliseconds(200))
            }
            Task {
                try? await Task.sleep(for: .milliseconds(100))
                coordinator.stop(emitCallback: false)
            }
        }

        await coordinator.resume()
        await Self.settle(coordinator)

        #expect(resumedCount == 0)
        #expect(coordinator.audioEngine.isRunning == false)
        #expect(coordinator.canResumePlayback == false)
    }

    // MARK: - Helpers

    private static let replaySamples = [Float](repeating: 0, count: 24_000)

    /// Kept so the streams they feed never finish on their own.
    private static var endlessStreamContinuations: [AsyncThrowingStream<KeyVoxTTSAudioFrame, Error>.Continuation] = []

    /// A synthesis that keeps going until playback is stopped.
    private static func endlessStream() -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        let (stream, continuation) = AsyncThrowingStream<KeyVoxTTSAudioFrame, Error>.makeStream()
        endlessStreamContinuations.append(continuation)
        return stream
    }

    /// A coordinator whose engine the session stops the way the system does.
    private static func makeCoordinator(_ audioSession: LateLandingAudioSession) -> TTSPlaybackCoordinator {
        let coordinator = TTSPlaybackCoordinator(audioSession: audioSession)
        audioSession.engine = coordinator.audioEngine
        return coordinator
    }

    /// Waits until every audio session operation queued so far, and any queued while waiting,
    /// has finished.
    private static func settle(_ coordinator: TTSPlaybackCoordinator) async {
        while let tail = coordinator.audioSessionOperationTail {
            await tail.value
            if coordinator.audioSessionOperationTail == tail { return }
        }
    }
}

/// A session whose activations and deactivations land a little after they are asked for, the
/// way the asynchronous system calls do on iOS 27: a deactivation still under way lands after
/// any activation asked meanwhile, and a deactivation stops the engine when it lands after such
/// an activation or was asked while the engine ran.
@MainActor
private final class LateLandingAudioSession: TTSPlaybackAudioSessionControlling {
    var currentOutputPortTypes: [AVAudioSession.Port] = []
    let ioBufferDuration: TimeInterval = 0
    var activatesAsynchronously: Bool { true }
    /// Runs as the activation or deactivation with that number, counted from 1, is asked for.
    var beforeActivation: [Int: @MainActor () -> Void] = [:]
    var beforeDeactivation: [Int: @MainActor () -> Void] = [:]
    /// The numbers of the activations that fail.
    var failingActivations: Set<Int> = []
    /// The engine a deactivation stops.
    var engine: AVAudioEngine?
    private(set) var isActive = false
    private(set) var categories: [AVAudioSession.Category] = []
    private(set) var deactivationCount = 0
    private var activationCount = 0
    private var activationsUnderWay: Set<Int> = []

    func activateAsynchronously() async throws {
        activationCount += 1
        let activationNumber = activationCount
        activationsUnderWay.insert(activationNumber)
        defer { activationsUnderWay.remove(activationNumber) }
        beforeActivation[activationNumber]?()
        try await Task.sleep(for: .milliseconds(20))
        if failingActivations.contains(activationNumber) {
            throw CocoaError(.featureUnsupported)
        }
        isActive = true
    }

    func deactivateAsynchronously(notifyOthers: Bool) async throws {
        deactivationCount += 1
        let activationsBefore = activationCount
        let engineRanWhenAsked = engine?.isRunning == true
        beforeDeactivation[deactivationCount]?()
        try await Task.sleep(for: .milliseconds(20))
        var landsAfterAnActivation = false
        while activationsUnderWay.contains(where: { $0 > activationsBefore }) {
            landsAfterAnActivation = true
            try await Task.sleep(for: .milliseconds(5))
        }
        isActive = false
        if engineRanWhenAsked || landsAfterAnActivation {
            engine?.stop()
        }
    }

    func setCategory(
        _ category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        policy: AVAudioSession.RouteSharingPolicy,
        options: AVAudioSession.CategoryOptions
    ) throws {
        categories.append(category)
    }

    func setCategory(
        _ category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        options: AVAudioSession.CategoryOptions
    ) throws {
        categories.append(category)
    }

    func overrideOutputAudioPort(_ portOverride: AVAudioSession.PortOverride) throws {}

    func setAllowHapticsAndSystemSoundsDuringRecording(_ inValue: Bool) throws {}

    func setActive(_ active: Bool, options: AVAudioSession.SetActiveOptions) throws {
        isActive = active
    }
}
