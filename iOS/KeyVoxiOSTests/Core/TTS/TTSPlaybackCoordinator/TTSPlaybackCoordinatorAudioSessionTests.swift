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
}

private final class AudioSessionActivationSpy: TTSPlaybackAudioSessionControlling {
    var currentOutputPortTypes: [AVAudioSession.Port] = []
    let ioBufferDuration: TimeInterval = 0
    private(set) var activeStates: [Bool] = []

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
        activeStates.append(active)
    }
}
