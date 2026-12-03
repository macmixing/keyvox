import AVFoundation
import Testing
@testable import KeyVox_iOS

/// Checks how the audio session is turned on and off between one playback and the next.
@MainActor
struct TTSPlaybackCoordinatorAudioSessionTests {
    @Test func anActivationWaitsForADeactivationStillUnderWay() async throws {
        let audioSession = AudioSessionActivationSpy()
        let coordinator = TTSPlaybackCoordinator(audioSession: audioSession)
        coordinator.hasActivatedAudioSession = true
        coordinator.configuredAudioSessionMode = .playback
        // The stop before the next playback leaves its deactivation under way.
        coordinator.pendingAudioSessionDeactivation = Task { @MainActor in
            await Task.yield()
            try? coordinator.deactivatePlaybackAudioSessionSynchronously(notifyOthers: true)
        }

        try await coordinator.configureAudioSession()

        #expect(audioSession.activeStates == [false, true])
        #expect(coordinator.hasActivatedAudioSession)
        #expect(coordinator.configuredAudioSessionMode == .playback)
    }

    @Test func aStopWhileAPlaybackWaitsForTheSessionCallsItOff() async {
        let coordinator = TTSPlaybackCoordinator(audioSession: AudioSessionActivationSpy())
        // The deactivation the next playback waits for, with a stop coming in during that wait.
        coordinator.pendingAudioSessionDeactivation = Task { @MainActor in
            await Task.yield()
            coordinator.stop(emitCallback: false)
        }

        await coordinator.play(AsyncThrowingStream { $0.finish() })

        #expect(coordinator.playbackTask == nil)
        #expect(coordinator.audioEngine.isRunning == false)
    }

    @Test func aPlaybackCalledOffByAStopTurnsTheSessionBackOff() async {
        let audioSession = AudioSessionActivationSpy()
        let coordinator = TTSPlaybackCoordinator(audioSession: audioSession)
        coordinator.pendingAudioSessionDeactivation = Task { @MainActor in
            await Task.yield()
            coordinator.stop(emitCallback: false)
        }

        await coordinator.play(AsyncThrowingStream { $0.finish() })

        #expect(audioSession.activeStates.last == false)
        #expect(coordinator.hasActivatedAudioSession == false)
    }

    @Test func aPlaybackCalledOffByANewerStartLeavesTheSessionOn() async {
        let audioSession = AudioSessionActivationSpy()
        let coordinator = TTSPlaybackCoordinator(audioSession: audioSession)
        coordinator.pendingAudioSessionDeactivation = Task { @MainActor in
            await Task.yield()
            Self.beginNewerStart(on: coordinator)
        }

        await coordinator.play(AsyncThrowingStream { $0.finish() })

        #expect(audioSession.activeStates.last == true)
        #expect(coordinator.hasActivatedAudioSession)
    }

    @Test func aSetupFailureOfAPlaybackCalledOffLeavesTheNewerStartAlone() async {
        let audioSession = AudioSessionActivationSpy()
        audioSession.failsActivation = true
        let coordinator = TTSPlaybackCoordinator(audioSession: audioSession)
        var failureCount = 0
        coordinator.onPlaybackFailed = { _ in failureCount += 1 }
        var newerSessionID: UUID?
        coordinator.pendingAudioSessionDeactivation = Task { @MainActor in
            await Task.yield()
            newerSessionID = Self.beginNewerStart(on: coordinator)
        }

        await coordinator.play(AsyncThrowingStream { $0.finish() })

        #expect(failureCount == 0)
        #expect(coordinator.playbackSessionID == newerSessionID)
    }

    /// What a newer start does before it sets the session up.
    @discardableResult
    private static func beginNewerStart(on coordinator: TTSPlaybackCoordinator) -> UUID {
        let sessionID = UUID()
        coordinator.playbackSessionID = sessionID
        coordinator.latestAudioSessionSetupID = sessionID
        return sessionID
    }
}

private final class AudioSessionActivationSpy: TTSPlaybackAudioSessionControlling {
    var currentOutputPortTypes: [AVAudioSession.Port] = []
    let ioBufferDuration: TimeInterval = 0
    private(set) var activeStates: [Bool] = []
    var failsActivation = false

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
        if active, failsActivation {
            throw CocoaError(.featureUnsupported)
        }
        activeStates.append(active)
    }
}
