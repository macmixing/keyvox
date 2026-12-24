import AVFAudio
import Combine
import Foundation
import KeyVoxTTS
import Testing
import UIKit
@testable import KeyVox_iOS

@MainActor
struct TTSManagerLifecycleTests {
    @Test func appDidBecomeActiveRequestsImmediateForegroundSynthesis() async throws {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.manager.playbackCoordinator.isBackgroundTransitionArmed = true

        harness.manager.handleAppDidBecomeActive()
        try await waitUntil { harness.engine.prepareForegroundCallCount > 0 }

        #expect(harness.engine.immediateForegroundRequestCount == 1)
        #expect(harness.engine.prepareForegroundCallCount == 1)
        #expect(harness.manager.playbackCoordinator.isBackgroundTransitionArmed == false)
    }

    @Test func appWillResignActivePausesUnsafePlayback() async throws {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.manager.activeRequest = makeRequest(createdAt: 2)
        harness.manager.hasStartedPlaybackForActiveRequest = true
        harness.manager.updateState(.playing)
        await armPlaybackCoordinatorForPause(harness.manager.playbackCoordinator)

        harness.manager.handleAppWillResignActive()
        try await waitUntil { harness.engine.prepareBackgroundCallCount > 0 }

        #expect(harness.engine.immediateBackgroundRequestCount == 1)
        #expect(harness.engine.prepareBackgroundCallCount == 1)
        #expect(harness.manager.isPlaybackPaused)
        #expect(harness.manager.playbackCoordinator.isPaused)
        #expect(harness.manager.playbackCoordinator.isBackgroundTransitionArmed)
    }

    @Test func protectedDataLockContinuesSafePlaybackWithoutPausing() async throws {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.manager.activeRequest = makeRequest(createdAt: 3)
        harness.manager.hasStartedPlaybackForActiveRequest = true
        harness.manager.updateState(.playing)
        harness.manager.playbackCoordinator.didStartPlayback = true
        harness.manager.playbackCoordinator.isPaused = false
        harness.manager.playbackCoordinator.isBackgroundSafeState = true
        harness.manager.playbackCoordinator.hasObservedBackgroundSafeCompute = true

        harness.manager.handleProtectedDataWillBecomeUnavailableNotification(
            Notification(name: UIApplication.protectedDataWillBecomeUnavailableNotification)
        )
        try await waitUntil { harness.engine.prepareBackgroundCallCount > 0 }

        #expect(harness.engine.immediateBackgroundRequestCount == 1)
        #expect(harness.engine.prepareBackgroundCallCount == 1)
        #expect(harness.manager.isPlaybackPaused == false)
    }

    @Test func appDidBecomeActiveDuringProtectedDataLockDoesNotRestoreForegroundSynthesis() async throws {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.manager.activeRequest = makeRequest(createdAt: 4)
        harness.manager.hasStartedPlaybackForActiveRequest = true
        harness.manager.updateState(.playing)
        harness.manager.playbackCoordinator.didStartPlayback = true
        harness.manager.playbackCoordinator.isPaused = false
        harness.manager.playbackCoordinator.isBackgroundSafeState = true
        harness.manager.playbackCoordinator.hasObservedBackgroundSafeCompute = true

        harness.manager.handleProtectedDataWillBecomeUnavailableNotification(
            Notification(name: UIApplication.protectedDataWillBecomeUnavailableNotification)
        )
        try await waitUntil { harness.engine.prepareBackgroundCallCount > 0 }

        harness.manager.handleAppDidBecomeActive()
        await settleLifecycleTasks()

        #expect(harness.engine.immediateBackgroundRequestCount == 1)
        #expect(harness.engine.prepareBackgroundCallCount == 1)
        #expect(harness.engine.immediateForegroundRequestCount == 0)
        #expect(harness.engine.prepareForegroundCallCount == 0)
    }

    @Test func protectedDataLockPausesUnsafePlayback() async throws {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.manager.activeRequest = makeRequest(createdAt: 5)
        harness.manager.hasStartedPlaybackForActiveRequest = true
        harness.manager.updateState(.playing)
        await armPlaybackCoordinatorForPause(harness.manager.playbackCoordinator)

        harness.manager.handleProtectedDataWillBecomeUnavailableNotification(
            Notification(name: UIApplication.protectedDataWillBecomeUnavailableNotification)
        )
        try await waitUntil { harness.engine.prepareBackgroundCallCount > 0 }

        #expect(harness.engine.immediateBackgroundRequestCount == 1)
        #expect(harness.engine.prepareBackgroundCallCount == 1)
        #expect(harness.manager.isPlaybackPaused)
        #expect(harness.manager.playbackCoordinator.isPaused)
    }

    @Test func defaultSpeakTimeoutKeepsRuntimeWarmForFiveMinutes() {
        let harness = makeHarness()
        defer { harness.cleanup() }

        #expect(harness.manager.settingsStore.speakTimeoutTiming == .fiveMinutes)
    }

    @Test func replayablePlaybackReadyUnloadsTTSEngineWhenSpeakTimeoutIsImmediate() {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.manager.settingsStore.speakTimeoutTiming = .immediately
        harness.engine.isPreparedForSynthesis = true
        harness.manager.activeRequest = makeRequest(createdAt: 5)

        harness.manager.handleReplayablePlaybackReady()

        #expect(harness.engine.unloadCallCount == 1)
    }

    @Test func replayablePlaybackReadyRetainsTTSEngineWhenSpeakTimeoutIsTimed() {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.engine.isPreparedForSynthesis = true
        harness.manager.activeRequest = makeRequest(createdAt: 6)

        harness.manager.handleReplayablePlaybackReady()

        #expect(harness.engine.unloadCallCount == 0)
        #expect(harness.engine.isPreparedForSynthesis)
    }

    @Test func stopPlaybackSchedulesTTSEngineUnloadWhenSpeakTimeoutIsTimed() async {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.engine.isPreparedForSynthesis = true
        harness.manager.activeRequest = makeRequest(createdAt: 7)

        await harness.manager.stopPlayback()

        #expect(harness.engine.unloadCallCount == 0)
        #expect(harness.manager.runtimeUnloadTask != nil)
        #expect(harness.manager.pendingRuntimeUnloadReason == .stopPlayback)
    }

    @Test func stopPlaybackUnloadsTTSEngineWhenSpeakTimeoutIsImmediate() async {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.manager.settingsStore.speakTimeoutTiming = .immediately
        harness.engine.isPreparedForSynthesis = true
        harness.manager.activeRequest = makeRequest(createdAt: 8)

        await harness.manager.stopPlayback()

        #expect(harness.engine.unloadCallCount == 1)
    }

    @Test func stopPlaybackRetainsTTSEngineWhenSpeakTimeoutIsNever() async {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.manager.settingsStore.speakTimeoutTiming = .never
        harness.engine.isPreparedForSynthesis = true
        harness.manager.activeRequest = makeRequest(createdAt: 9)

        await harness.manager.stopPlayback()

        #expect(harness.engine.unloadCallCount == 0)
        #expect(harness.manager.runtimeUnloadTask == nil)
        #expect(harness.engine.isPreparedForSynthesis)
    }

    @Test func changingFromNeverToTimedSchedulesTTSEngineUnloadImmediately() {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.manager.settingsStore.speakTimeoutTiming = .never
        harness.engine.isPreparedForSynthesis = true

        harness.manager.settingsStore.speakTimeoutTiming = .fiveMinutes

        #expect(harness.engine.unloadCallCount == 0)
        #expect(harness.manager.runtimeUnloadTask != nil)
        #expect(harness.manager.pendingRuntimeUnloadReason == .settingChangedToTimed)
    }

    @Test func changingFromTimedToNeverCancelsPendingTTSEngineUnload() async {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.engine.isPreparedForSynthesis = true
        harness.manager.activeRequest = makeRequest(createdAt: 10)

        await harness.manager.stopPlayback()
        #expect(harness.manager.runtimeUnloadTask != nil)

        harness.manager.settingsStore.speakTimeoutTiming = .never

        #expect(harness.manager.runtimeUnloadTask == nil)
        #expect(harness.manager.pendingRuntimeUnloadReason == nil)
        #expect(harness.engine.isPreparedForSynthesis)
    }

    @Test func playbackErrorSchedulesTTSEngineUnloadWhenSpeakTimeoutIsTimed() async throws {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.engine.isPreparedForSynthesis = true
        harness.manager.activeRequest = makeRequest(createdAt: 11)

        harness.manager.handleError("synthetic failure")
        try await waitUntil { harness.manager.runtimeUnloadTask != nil }

        #expect(harness.engine.unloadCallCount == 0)
        #expect(harness.manager.runtimeUnloadTask != nil)
    }

    @Test func warmRuntimeStartMarksCurrentPlaybackWarm() async {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.engine.isPreparedForSynthesis = true
        harness.engine.keepsAudioStreamOpen = true

        await harness.manager.startPlayback(makeRequest(createdAt: 12))

        #expect(harness.manager.isCurrentPlaybackWarmStart)
    }

    @Test func appDidBecomeActivePrewarmsTheSpeakAUAndSchedulesItsRelease() async {
        let harness = makeHarness()
        defer { harness.cleanup() }
        harness.engine.synthesisKeepsSpeedInBackground = true

        harness.manager.handleAppDidBecomeActive()
        await harness.manager.runtimePrewarmTask?.value

        #expect(harness.engine.isPreparedForSynthesis)
        #expect(harness.engine.prewarmedVoiceIDs == [harness.manager.settingsStore.ttsVoice.rawValue])
        #expect(harness.manager.pendingRuntimeUnloadReason == .prewarmUnused)
        #expect(harness.engine.unloadCallCount == 0)
    }

    @Test func appDidBecomeActiveSkipsThePrewarmWhenSpeakTimeoutIsImmediate() async {
        let harness = makeHarness()
        defer { harness.cleanup() }
        harness.engine.synthesisKeepsSpeedInBackground = true
        harness.manager.settingsStore.speakTimeoutTiming = .immediately

        harness.manager.handleAppDidBecomeActive()
        await harness.manager.runtimePrewarmTask?.value

        #expect(harness.engine.isPreparedForSynthesis == false)
        #expect(harness.engine.prewarmedVoiceIDs.isEmpty)
    }

    @Test func prewarmLoadsNothingInTheAppWithoutTheSpeakAU() async {
        let harness = makeHarness()
        defer { harness.cleanup() }

        harness.manager.handleAppDidBecomeActive()
        await harness.manager.runtimePrewarmTask?.value

        #expect(harness.engine.isPreparedForSynthesis == false)
        #expect(harness.engine.prewarmedVoiceIDs.isEmpty)
        #expect(harness.manager.pendingRuntimeUnloadReason == nil)
    }

    @Test func runtimeUnloadRedrawsViewsShowingRuntimeWarmth() async throws {
        let harness = makeHarness()
        defer { harness.cleanup() }
        try await harness.engine.prepareIfNeeded()
        var changeCount = 0
        let subscription = harness.manager.objectWillChange.sink { changeCount += 1 }
        defer { subscription.cancel() }

        harness.manager.unloadRuntimeImmediately(reason: .speakTimeoutExpired)

        #expect(harness.engine.unloadCallCount == 1)
        #expect(changeCount == 1)
    }

    @Test func pausingFullyGeneratedPlaybackSchedulesTTSEngineUnload() {
        let harness = makeHarness()
        defer { harness.cleanup() }
        markCurrentRequestFullyGenerated(harness, createdAt: 20)

        harness.manager.handlePlaybackPaused()

        #expect(harness.engine.unloadCallCount == 0)
        #expect(harness.manager.runtimeUnloadTask != nil)
        #expect(harness.manager.pendingRuntimeUnloadReason == .playbackPaused)
    }

    @Test func pausedPlaybackStillGeneratingSchedulesTTSEngineUnloadOnceItsAudioIsAllGenerated() {
        let harness = makeHarness()
        defer { harness.cleanup() }
        harness.engine.isPreparedForSynthesis = true
        harness.manager.activeRequest = makeRequest(createdAt: 21)
        harness.manager.updateState(.playing)

        harness.manager.handlePlaybackPaused()
        #expect(harness.manager.runtimeUnloadTask == nil)

        harness.manager.playbackCoordinator.replayablePlaybackSamples = [0]
        harness.manager.handleReplayablePlaybackReady()

        #expect(harness.engine.unloadCallCount == 0)
        #expect(harness.manager.pendingRuntimeUnloadReason == .playbackPaused)
    }

    @Test func resumingPausedPlaybackCancelsTheScheduledTTSEngineUnload() {
        let harness = makeHarness()
        defer { harness.cleanup() }
        markCurrentRequestFullyGenerated(harness, createdAt: 22)
        harness.manager.handlePlaybackPaused()

        harness.manager.handlePlaybackResumed()

        #expect(harness.manager.runtimeUnloadTask == nil)
        #expect(harness.manager.pendingRuntimeUnloadReason == nil)
        #expect(harness.engine.unloadCallCount == 0)
    }

    @Test func pausedPlaybackResumesAfterTheSpeakTimeoutUnloadedTheTTSEngine() async {
        let harness = makeHarness()
        defer { harness.cleanup() }
        markCurrentRequestFullyGenerated(harness, createdAt: 23)
        harness.manager.hasStartedPlaybackForActiveRequest = true
        harness.manager.playbackCoordinator.synthesisKeepsSpeedInBackground = true
        await armPlaybackCoordinatorForPause(harness.manager.playbackCoordinator)

        harness.manager.pausePlayback()
        #expect(harness.manager.isPlaybackPaused)
        #expect(harness.manager.pendingRuntimeUnloadReason == .playbackPaused)
        harness.manager.unloadRuntimeImmediately(reason: .speakTimeoutExpired)
        #expect(harness.engine.unloadCallCount == 1)

        harness.manager.resumePlayback()
        for _ in 0..<200 where harness.manager.isPlaybackPaused {
            try? await Task.sleep(for: .milliseconds(10))
        }

        #expect(harness.manager.isPlaybackPaused == false)
        #expect(harness.manager.playbackCoordinator.isPaused == false)
        #expect(harness.manager.state == .playing)
        #expect(harness.manager.lastErrorMessage == nil)
        #expect(harness.engine.isPreparedForSynthesis == false)
    }

    @Test func playbackStartedInTheBackgroundRequestsBackgroundContinuationBeforeItsStream() async {
        let harness = makeHarness(applicationState: .background)
        defer { harness.cleanup() }
        harness.engine.keepsAudioStreamOpen = true

        await harness.manager.startPlayback(makeRequest(createdAt: 24))

        #expect(harness.engine.immediateBackgroundRequestCountAtStreamStart == 1)
    }

    @Test func playbackStartedInTheAppRequestsNoBackgroundContinuation() async {
        let harness = makeHarness(applicationState: .active)
        defer { harness.cleanup() }
        harness.engine.keepsAudioStreamOpen = true

        await harness.manager.startPlayback(makeRequest(createdAt: 25))

        #expect(harness.engine.immediateBackgroundRequestCountAtStreamStart == 0)
        #expect(harness.engine.immediateBackgroundRequestCount == 0)
    }

    @Test func noPausedUnloadSurvivesAResumeWhoseGenerationEndedWhileItWaited() {
        let harness = makeHarness()
        defer { harness.cleanup() }
        harness.engine.isPreparedForSynthesis = true
        harness.manager.activeRequest = makeRequest(createdAt: 26)
        harness.manager.updateState(.playing)
        harness.manager.handlePlaybackPaused()

        harness.manager.resumePlayback()
        harness.manager.playbackCoordinator.replayablePlaybackSamples = [0]
        harness.manager.handleReplayablePlaybackReady()
        harness.manager.handlePlaybackResumed()

        #expect(harness.manager.runtimeUnloadTask == nil)
        #expect(harness.manager.pendingRuntimeUnloadReason == nil)
    }

    @Test func pausingAgainBeforeAResumeTakesEffectKeepsTheScheduledTTSEngineUnload() async {
        let harness = makeHarness()
        defer { harness.cleanup() }
        markCurrentRequestFullyGenerated(harness, createdAt: 27)
        harness.manager.hasStartedPlaybackForActiveRequest = true
        harness.manager.playbackCoordinator.synthesisKeepsSpeedInBackground = true
        let coordinator = harness.manager.playbackCoordinator
        await armPlaybackCoordinatorForPause(coordinator)
        // Running playback with audio left to play fades out before it halts.
        coordinator.activePlaybackSamples = Array(repeating: 0, count: 48_000)
        coordinator.overrideIsPlayerNodePlaying = true
        coordinator.overrideRunningPlayerSampleTime = 12_000

        harness.manager.pausePlayback()
        #expect(coordinator.pendingFadeOutTask != nil)
        harness.manager.resumePlayback()
        await settleLifecycleTasks()
        #expect(harness.manager.playbackCoordinator.isResumeAwaitingFadeOut)
        harness.manager.pausePlayback()

        #expect(harness.manager.pendingRuntimeUnloadReason == .playbackPaused)
        try? await Task.sleep(for: .milliseconds(300))
        #expect(harness.manager.isPlaybackPaused)
        #expect(harness.manager.pendingRuntimeUnloadReason == .playbackPaused)
    }

    @Test func changingFromNeverToTimedSchedulesTTSEngineUnloadForPausedFullyGeneratedPlayback() {
        let harness = makeHarness()
        defer { harness.cleanup() }
        harness.manager.settingsStore.speakTimeoutTiming = .never
        markCurrentRequestFullyGenerated(harness, createdAt: 28)
        harness.manager.handlePlaybackPaused()
        #expect(harness.manager.runtimeUnloadTask == nil)

        harness.manager.settingsStore.speakTimeoutTiming = .fifteenMinutes

        #expect(harness.engine.unloadCallCount == 0)
        #expect(harness.manager.runtimeUnloadTask != nil)
        #expect(harness.manager.pendingRuntimeUnloadReason == .playbackPaused)
    }

    @Test func changingFromNeverToImmediateUnloadsTTSEngineForPausedFullyGeneratedPlayback() {
        let harness = makeHarness()
        defer { harness.cleanup() }
        harness.manager.settingsStore.speakTimeoutTiming = .never
        markCurrentRequestFullyGenerated(harness, createdAt: 29)
        harness.manager.handlePlaybackPaused()

        harness.manager.settingsStore.speakTimeoutTiming = .immediately

        #expect(harness.engine.unloadCallCount == 1)
    }

    @Test func playbackStartedInTheBackgroundRequestsBackgroundContinuationBeforeItsVoiceIsPrepared() async {
        let harness = makeHarness(applicationState: .background)
        defer { harness.cleanup() }
        harness.engine.keepsAudioStreamOpen = true

        await harness.manager.startPlayback(makeRequest(createdAt: 30))

        #expect(harness.engine.immediateBackgroundRequestCountAtVoicePrewarm == 1)
        #expect(harness.engine.immediateForegroundRequestCount == 0)
        #expect(harness.engine.prepareForegroundCallCount == 0)
    }

    /// Playing a request whose audio is all generated, on a warm engine.
    private func markCurrentRequestFullyGenerated(_ harness: TTSManagerLifecycleHarness, createdAt: TimeInterval) {
        let request = makeRequest(createdAt: createdAt)
        harness.engine.isPreparedForSynthesis = true
        harness.manager.activeRequest = request
        harness.manager.lastReplayableRequest = request
        harness.manager.hasReplayablePlayback = true
        harness.manager.updateState(.playing)
    }

    private func makeHarness(applicationState: UIApplication.State? = nil) -> TTSManagerLifecycleHarness {
        let suiteName = "TTSManagerLifecycleTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let replayCache = TTSReplayCache()
        replayCache.clear()

        let engine = SpyTTSEngine()
        let playbackCoordinator = TTSPlaybackCoordinator(audioSession: StubTTSPlaybackAudioSession())
        let manager = TTSManager(
            settingsStore: AppSettingsStore(defaults: defaults),
            appHaptics: StubAppHaptics(),
            keyboardBridge: KeyVoxKeyboardBridge(),
            engine: engine,
            playbackCoordinator: playbackCoordinator,
            purchaseGate: StubTTSPurchaseGate(),
            replayCache: replayCache,
            applicationStateProvider: applicationState.map { state in { state } }
        )

        return TTSManagerLifecycleHarness(
            defaults: defaults,
            suiteName: suiteName,
            replayCache: replayCache,
            engine: engine,
            manager: manager
        )
    }

    private func makeRequest(createdAt: TimeInterval) -> KeyVox_iOS.KeyVoxTTSRequest {
        KeyVox_iOS.KeyVoxTTSRequest(
            id: UUID(),
            text: "Lifecycle testing request",
            createdAt: createdAt,
            sourceSurface: KeyVox_iOS.KeyVoxTTSRequestSourceSurface.app,
            voiceID: AppSettingsStore.TTSVoice.alba.rawValue,
            kind: KeyVox_iOS.KeyVoxTTSRequestKind.speakClipboardText
        )
    }

    private func settleLifecycleTasks() async {
        await Task.yield()
        await Task.yield()
    }

    private func armPlaybackCoordinatorForPause(_ playbackCoordinator: TTSPlaybackCoordinator) async {
        playbackCoordinator.didStartPlayback = true
        playbackCoordinator.isPaused = false
        playbackCoordinator.isReplayingCachedAudio = false
        playbackCoordinator.playbackSessionID = UUID()
        playbackCoordinator.configureAudioGraphIfNeeded()
        let samples = Array(repeating: Float(0), count: 24_000)
        if let buffer = playbackCoordinator.makeBuffer(from: samples) {
            try? await playbackCoordinator.configureAudioSession()
            try? playbackCoordinator.audioEngine.start()
            playbackCoordinator.scheduleBuffer(
                buffer,
                chunkDebugID: "test-buffer",
                chunkIndex: nil
            )
        }
        playbackCoordinator.playerNode.play()
    }
}

@MainActor
private struct TTSManagerLifecycleHarness {
    let defaults: UserDefaults
    let suiteName: String
    let replayCache: TTSReplayCache
    let engine: SpyTTSEngine
    let manager: TTSManager

    func cleanup() {
        manager.cancelScheduledRuntimeUnload(logContext: "testCleanup")
        engine.finishPendingStream()
        manager.endBackgroundTaskIfNeeded()
        manager.playbackCoordinator.playerNode.stop()
        manager.playbackCoordinator.audioEngine.stop()
        replayCache.clear()
        defaults.removePersistentDomain(forName: suiteName)
    }
}

@MainActor
private final class SpyTTSEngine: TTSEngine {
    var isPreparedForSynthesis = false
    var synthesisKeepsSpeedInBackground = false
    private(set) var prewarmedVoiceIDs: [String] = []
    var keepsAudioStreamOpen = false
    private(set) var immediateForegroundRequestCount = 0
    private(set) var immediateBackgroundRequestCount = 0
    private(set) var prepareForegroundCallCount = 0
    private(set) var prepareBackgroundCallCount = 0
    private(set) var unloadCallCount = 0
    /// How many background continuation requests had come in when the latest stream was made.
    private(set) var immediateBackgroundRequestCountAtStreamStart: Int?
    /// How many background continuation requests had come in when the latest voice was prepared.
    private(set) var immediateBackgroundRequestCountAtVoicePrewarm: Int?
    private var pendingStreamContinuation: AsyncThrowingStream<KeyVoxTTSAudioFrame, Error>.Continuation?

    func prepareIfNeeded() async throws {
        isPreparedForSynthesis = true
    }

    func prewarmVoiceIfNeeded(voiceID: String) async throws {
        immediateBackgroundRequestCountAtVoicePrewarm = immediateBackgroundRequestCount
        prewarmedVoiceIDs.append(voiceID)
    }

    func prewarmOutsideApp(voiceID: String) async throws -> Bool {
        guard synthesisKeepsSpeedInBackground else { return false }
        isPreparedForSynthesis = true
        prewarmedVoiceIDs.append(voiceID)
        return true
    }

    func unloadIfNeeded() {
        unloadCallCount += 1
        isPreparedForSynthesis = false
    }

    func requestForegroundSynthesisImmediately() {
        immediateForegroundRequestCount += 1
    }

    func requestBackgroundContinuationImmediately() {
        immediateBackgroundRequestCount += 1
    }

    func prepareForForegroundSynthesis() async {
        prepareForegroundCallCount += 1
    }

    func prepareForBackgroundContinuation() async {
        prepareBackgroundCallCount += 1
    }

    func makeAudioStream(
        for text: String,
        voiceID: String,
        onBackgroundSpeedLost: @escaping @MainActor () -> KeyVoxTTSComputeMode
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        immediateBackgroundRequestCountAtStreamStart = immediateBackgroundRequestCount
        return AsyncThrowingStream { continuation in
            if keepsAudioStreamOpen == false {
                continuation.finish()
            } else {
                finishPendingStream()
                pendingStreamContinuation = continuation
            }
        }
    }

    func finishPendingStream() {
        pendingStreamContinuation?.finish()
        pendingStreamContinuation = nil
    }
}

private struct StubAppHaptics: AppHapticsEmitting {
    func emit(_ event: AppHapticEvent) {}
    func light() {}
    func medium() {}
    func selection() {}
    func success() {}
    func warning() {}
}

private final class StubTTSPurchaseGate: TTSPurchaseGating {
    var isTTSUnlocked = true
    var remainingFreeTTSSpeaksToday = 2
    var canStartNewTTSSpeak = true

    func refreshUsageIfNeeded() {}
    func presentUnlockSheet() {}
    func dismissUnlockSheet() {}
    func consumeFreeTTSSpeakIfNeeded() {}
}

private final class StubTTSPlaybackAudioSession: TTSPlaybackAudioSessionControlling {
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
