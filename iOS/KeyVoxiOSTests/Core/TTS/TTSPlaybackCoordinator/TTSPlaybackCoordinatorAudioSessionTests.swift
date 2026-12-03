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
        let coordinator = TTSPlaybackCoordinator(audioSession: audioSession)
        audioSession.beforeActivation[1] = { coordinator.stop(emitCallback: false) }

        await coordinator.play(Self.endlessStream())
        await Self.settle(coordinator)

        #expect(audioSession.isActive == false)
        #expect(coordinator.playbackTask == nil)
        #expect(coordinator.audioEngine.isRunning == false)
    }

    @Test func aStopDuringAReplaysSetupLeavesTheSessionOff() async {
        let audioSession = LateLandingAudioSession()
        let coordinator = TTSPlaybackCoordinator(audioSession: audioSession)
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
        let coordinator = TTSPlaybackCoordinator(audioSession: audioSession)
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
        let coordinator = TTSPlaybackCoordinator(audioSession: audioSession)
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
        let coordinator = TTSPlaybackCoordinator(audioSession: audioSession)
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

    @Test func aNewerStartThatFailsLeavesTheSessionOff() async {
        let audioSession = LateLandingAudioSession()
        audioSession.failingActivations = [2]
        let coordinator = TTSPlaybackCoordinator(audioSession: audioSession)
        var failureCount = 0
        coordinator.onPlaybackFailed = { _ in failureCount += 1 }
        var newerStart: Task<Void, Never>?
        // The newer start comes in while the older one's activation is under way.
        audioSession.beforeActivation[1] = {
            newerStart = Task { await coordinator.play(Self.endlessStream()) }
        }

        await coordinator.play(Self.endlessStream())
        await newerStart?.value
        await Self.settle(coordinator)

        #expect(audioSession.isActive == false)
        #expect(failureCount == 1)
    }

    @Test func aNewerStartThatIsStoppedLeavesTheSessionOff() async {
        let audioSession = LateLandingAudioSession()
        let coordinator = TTSPlaybackCoordinator(audioSession: audioSession)
        var newerStart: Task<Void, Never>?
        audioSession.beforeActivation[1] = {
            newerStart = Task { await coordinator.play(Self.endlessStream()) }
        }
        audioSession.beforeActivation[2] = { coordinator.stop(emitCallback: false) }

        await coordinator.play(Self.endlessStream())
        await newerStart?.value
        await Self.settle(coordinator)

        #expect(audioSession.isActive == false)
        #expect(coordinator.audioEngine.isRunning == false)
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
/// way the asynchronous system calls do.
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
    private(set) var isActive = false
    private var activationCount = 0
    private var deactivationCount = 0

    func activateAsynchronously() async throws {
        activationCount += 1
        let activationNumber = activationCount
        beforeActivation[activationNumber]?()
        try await Task.sleep(for: .milliseconds(20))
        if failingActivations.contains(activationNumber) {
            throw CocoaError(.featureUnsupported)
        }
        isActive = true
    }

    func deactivateAsynchronously(notifyOthers: Bool) async throws {
        deactivationCount += 1
        beforeDeactivation[deactivationCount]?()
        try await Task.sleep(for: .milliseconds(20))
        isActive = false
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

    func setActive(_ active: Bool, options: AVAudioSession.SetActiveOptions) throws {
        isActive = active
    }
}
