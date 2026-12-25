import Combine
import Foundation
import KeyVoxCore
import Testing
@testable import KeyVox_iOS

@MainActor
struct TranscriptionManagerTests {
    @Test func enableSessionFromInactiveStartsMonitoringAndArmsTimeout() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        await harness.manager.performEnableSessionCommand()

        #expect(harness.manager.isSessionActive == true)
        #expect(harness.manager.state == .idle)
        #expect(harness.recorder.enableMonitoringCallCount == 1)
        #expect(harness.manager.sessionExpirationDate != nil)
    }

    @Test func settingsBackedFiveMinuteTimingArmsFiveMinuteTimeout() async throws {
        let harness = try makeHarness(sessionDisableTiming: .fiveMinutes)
        defer { harness.cleanup() }

        await harness.manager.performEnableSessionCommand()

        let expirationDate = try #require(harness.manager.sessionExpirationDate)
        let interval = expirationDate.timeIntervalSinceNow
        #expect(interval > 295)
        #expect(interval <= 300)
    }

    @Test func repeatedEnableSessionWhileActiveIsIgnored() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        await harness.manager.performEnableSessionCommand()
        await harness.manager.performEnableSessionCommand()

        #expect(harness.recorder.enableMonitoringCallCount == 1)
    }

    @Test func disableSessionWhileIdleStopsMonitoringImmediately() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        await harness.manager.performEnableSessionCommand()
        await harness.manager.performDisableSessionCommand()

        #expect(harness.manager.isSessionActive == false)
        #expect(harness.manager.sessionDisablePending == false)
        #expect(harness.recorder.stopMonitoringCallCount == 1)
        #expect(harness.recorder.lastStopMonitoringKeepAudioSessionActive == false)
        #expect(harness.manager.sessionExpirationDate == nil)
    }

    @Test func disableSessionWhileRecordingCancelsImmediatelyAndDisables() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "hello world", languageCode: "en", paragraphsText: nil, inlineText: nil)

        await harness.manager.performEnableSessionCommand()
        _ = await harness.manager.performStartRecordingCommand()
        await harness.manager.performDisableSessionCommand()

        await settleAsyncManagerWork()

        #expect(harness.manager.state == .idle)
        #expect(harness.manager.isSessionActive == false)
        #expect(harness.manager.sessionDisablePending == false)
        #expect(harness.recorder.cancelCurrentUtteranceCallCount == 1)
        #expect(harness.transcriptionService.transcribeCallCount == 0)
        #expect(harness.recorder.stopMonitoringCallCount == 1)
        #expect(harness.recorder.lastStopMonitoringKeepAudioSessionActive == false)
    }

    @Test func disableSessionWhileTranscribingCancelsImmediatelyAndDisables() async throws {
        let harness = try makeHarness(serviceShouldSuspend: true)
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "test phrase", languageCode: "en", paragraphsText: nil, inlineText: nil)

        await harness.manager.performEnableSessionCommand()
        _ = await harness.manager.performStartRecordingCommand()
        let task = Task { await harness.manager.performStopRecordingCommand() }
        await Task.yield()
        await Task.yield()

        #expect(harness.manager.state == .transcribing)
        await harness.manager.performDisableSessionCommand()

        harness.transcriptionService.resumeSuccess()
        _ = await task.value
        await settleAsyncManagerWork()

        #expect(harness.manager.state == .idle)
        #expect(harness.manager.isSessionActive == false)
        #expect(harness.manager.sessionDisablePending == false)
        #expect(harness.transcriptionService.cancelCallCount == 1)
        #expect(harness.recorder.stopMonitoringCallCount == 1)
        #expect(harness.recorder.lastStopMonitoringKeepAudioSessionActive == false)
    }

    @Test func idleTimeoutDisablesActiveIdleSession() async throws {
        let harness = try makeHarness(sessionPolicy: SessionPolicy(idleTimeout: 0.02))
        defer { harness.cleanup() }

        await harness.manager.performEnableSessionCommand()
        try await Task.sleep(nanoseconds: 80_000_000)
        await settleAsyncManagerWork()

        #expect(harness.manager.isSessionActive == false)
        #expect(harness.recorder.stopMonitoringCallCount == 1)
        #expect(harness.recorder.lastStopMonitoringKeepAudioSessionActive == false)
    }

    @Test func neverDisableTimingKeepsActiveIdleSessionAlive() async throws {
        let harness = try makeHarness(
            sessionDisableTiming: .never,
            sessionPolicy: SessionPolicy(idleTimeout: 0.02)
        )
        defer { harness.cleanup() }

        await harness.manager.performEnableSessionCommand()
        try await Task.sleep(nanoseconds: 80_000_000)
        await settleAsyncManagerWork()

        #expect(harness.manager.isSessionActive)
        #expect(harness.manager.sessionExpirationDate == nil)
        #expect(harness.recorder.stopMonitoringCallCount == 0)
    }

    @Test func idleTimeoutIsCancelledWhileRecordingAndRearmsAfterCompletion() async throws {
        let harness = try makeHarness(sessionPolicy: SessionPolicy(idleTimeout: 0.03))
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "hello", languageCode: "en", paragraphsText: nil, inlineText: nil)

        await harness.manager.performEnableSessionCommand()
        _ = await harness.manager.performStartRecordingCommand()
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(harness.manager.isSessionActive == true)
        #expect(harness.manager.state == .recording)

        _ = await harness.manager.performStopRecordingCommand()
        await settleAsyncManagerWork()
        try await Task.sleep(nanoseconds: 80_000_000)
        await settleAsyncManagerWork()

        #expect(harness.manager.isSessionActive == false)
        #expect(harness.recorder.stopMonitoringCallCount == 1)
        #expect(harness.recorder.lastStopMonitoringKeepAudioSessionActive == false)
    }

    @Test func enableSessionWithPermissionDeniedSurfacesError() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }
        harness.recorder.enableMonitoringError = AudioRecorderError.microphonePermissionDenied

        await harness.manager.performEnableSessionCommand()

        #expect(harness.manager.isSessionActive == false)
        #expect(harness.manager.lastErrorMessage == "Microphone access is required to start recording.")
    }

    @Test func cancelCurrentUtteranceWhileRecordingDiscardsWithoutTranscribing() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        await harness.manager.performEnableSessionCommand()
        _ = await harness.manager.performStartRecordingCommand()
        harness.recorder.currentCaptureDuration = 12
        harness.recorder.hasMeaningfulSpeechInCurrentCapture = true

        await harness.manager.performCancelCurrentUtterance()

        #expect(harness.manager.state == .idle)
        #expect(harness.recorder.cancelCurrentUtteranceCallCount == 1)
        #expect(harness.transcriptionService.transcribeCallCount == 0)
        #expect(harness.manager.isSessionActive == true)
    }

    @Test func cancelCurrentUtteranceWhileTranscribingCancelsAndReturnsToIdle() async throws {
        let harness = try makeHarness(serviceShouldSuspend: true)
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "test phrase", languageCode: "en", paragraphsText: nil, inlineText: nil)

        await harness.manager.performEnableSessionCommand()
        _ = await harness.manager.performStartRecordingCommand()
        let task = Task { await harness.manager.performStopRecordingCommand() }
        await Task.yield()
        await Task.yield()

        #expect(harness.manager.state == .transcribing)
        await harness.manager.performCancelCurrentUtterance()

        #expect(harness.manager.state == .idle)
        #expect(harness.transcriptionService.cancelCallCount == 1)
        harness.transcriptionService.resumeSuccess()
        _ = await task.value
    }

    @Test func abandonedRecordingCancellationKeepsSessionAlive() async throws {
        let harness = try makeHarness(sessionPolicy: SessionPolicy(
            idleTimeout: 300,
            noSpeechAbandonmentTimeout: 0.02,
            postSpeechInactivityTimeout: 180,
            emergencyUtteranceCap: 900
        ))
        defer { harness.cleanup() }

        await harness.manager.performEnableSessionCommand()
        _ = await harness.manager.performStartRecordingCommand()
        harness.recorder.currentCaptureDuration = 0.03
        harness.recorder.hasMeaningfulSpeechInCurrentCapture = false

        try await Task.sleep(nanoseconds: 80_000_000)
        await settleAsyncManagerWork()

        #expect(harness.manager.state == .idle)
        #expect(harness.manager.isSessionActive == true)
        #expect(harness.recorder.cancelCurrentUtteranceCallCount == 1)
        #expect(harness.transcriptionService.transcribeCallCount == 0)
    }

    @Test func emergencyUtteranceCapCancelsUtteranceAndKeepsSessionAlive() async throws {
        let harness = try makeHarness(sessionPolicy: SessionPolicy(
            idleTimeout: 300,
            noSpeechAbandonmentTimeout: 45,
            postSpeechInactivityTimeout: 180,
            emergencyUtteranceCap: 0.02
        ))
        defer { harness.cleanup() }

        await harness.manager.performEnableSessionCommand()
        _ = await harness.manager.performStartRecordingCommand()
        harness.recorder.currentCaptureDuration = 0.03
        harness.recorder.hasMeaningfulSpeechInCurrentCapture = true
        harness.recorder.timeSinceLastMeaningfulSpeech = 0.01

        try await Task.sleep(nanoseconds: 80_000_000)
        await settleAsyncManagerWork()

        #expect(harness.manager.state == .idle)
        #expect(harness.manager.isSessionActive == true)
        #expect(harness.recorder.cancelCurrentUtteranceCallCount == 1)
    }

    @Test func startFromIdleTransitionsToRecording() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        _ = await harness.manager.performStartRecordingCommand()

        #expect(harness.manager.state == .recording)
        #expect(harness.recorder.startCallCount == 1)
    }

    @Test func repeatedStartWhileRecordingIsIgnored() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        _ = await harness.manager.performStartRecordingCommand()
        _ = await harness.manager.performStartRecordingCommand()

        #expect(harness.manager.state == .recording)
        #expect(harness.recorder.startCallCount == 1)
    }

    @Test func stopWhileIdleIsNoOp() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        let result = await harness.manager.performStopRecordingCommand()

        #expect(result == .notRecording)
        #expect(harness.manager.state == .idle)
        #expect(harness.recorder.stopCallCount == 0)
    }

    @Test func stopFromRecordingPublishesLastTranscriptionTextAndReturnsToIdle() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "hello world", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()
        let result = await harness.manager.performStopRecordingCommand()
        await settleAsyncManagerWork()

        #expect(result == .completed(harness.manager.lastTranscriptionText ?? ""))
        #expect(harness.manager.state == .idle)
        #expect(harness.recorder.stopCallCount == 1)
        #expect(harness.manager.lastTranscriptionText != nil)
        #expect(harness.manager.lastErrorMessage == nil)
    }

    @Test func stopFromRecordingRecordsSpokenWordsIntoWeeklyStatsStore() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "hello world again", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()
        _ = await harness.manager.performStopRecordingCommand()
        await settleAsyncManagerWork()

        #expect(harness.weeklyWordStatsStore.combinedWordCount == 3)
        #expect(harness.weeklyWordStatsStore.snapshot.deviceWordCounts["test-device"] == 3)
    }

    @Test func stopFromRecordingWithCapsLockEnabledUppercasesFinalText() async throws {
        let harness = try makeHarness(capsLockEnabled: true)
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "hello world", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()
        _ = await harness.manager.performStopRecordingCommand()
        await settleAsyncManagerWork()

        #expect(harness.manager.lastTranscriptionText != nil)
        #expect(harness.manager.lastTranscriptionText == harness.manager.lastTranscriptionText?.uppercased())
    }

    @Test func stopSetsTranscribingWhileTranscriptionServiceIsInFlight() async throws {
        let harness = try makeHarness(serviceShouldSuspend: true)
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "test phrase", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()

        let task = Task { await harness.manager.performStopRecordingCommand() }
        await Task.yield()
        await Task.yield()

        #expect(harness.manager.state == .transcribing)
        #expect(harness.manager.isSessionActive)
        #expect(harness.recorder.stopMonitoringCallCount == 0)
        harness.transcriptionService.resumeSuccess()
        _ = await task.value
        await waitForManagerState(harness.manager, toBe: .idle)
        #expect(harness.manager.state == .idle)
    }

    @Test func immediateMicReleaseEndsSessionWhileTranscriptionContinues() async throws {
        let harness = try makeHarness(serviceShouldSuspend: true)
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "test phrase", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()
        let task = Task {
            await harness.manager.performStopRecordingCommand(releaseMicImmediately: true)
        }
        await Task.yield()
        await Task.yield()

        #expect(harness.manager.state == .transcribing)
        #expect(harness.manager.isSessionActive == false)
        #expect(harness.recorder.stopMonitoringCallCount == 1)
        #expect(harness.recorder.lastStopMonitoringKeepAudioSessionActive == false)
        #expect(harness.transcriptionService.cancelCallCount == 0)

        harness.transcriptionService.resumeSuccess()
        let result = await task.value
        await waitForManagerState(harness.manager, toBe: .idle)

        #expect(result == .completed(harness.manager.lastTranscriptionText ?? ""))
        #expect(harness.manager.lastTranscriptionText != nil)
    }

    @Test(arguments: [false, true])
    func shortcutStopRechecksTheLiveActivityAfterTranscription(activityEnds: Bool) async throws {
        let harness = try makeHarness(serviceShouldSuspend: true)
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(
            text: "test phrase",
            languageCode: "en",
            paragraphsText: nil,
            inlineText: nil
        )
        let activity = ShortcutLiveActivityProbe()
        let coordinator = ShortcutDictationCoordinator(
            sessionController: harness.manager,
            liveActivityCoordinator: activity
        )

        _ = await harness.manager.performStartRecordingCommand()
        let task = Task { await coordinator.toggleRecording() }
        await waitForManagerState(harness.manager, toBe: .transcribing)

        #expect(harness.manager.state == .transcribing)
        #expect(harness.recorder.stopMonitoringCallCount == 0)
        activity.isLiveActivityActive = !activityEnds
        harness.transcriptionService.resumeSuccess()
        let result = await task.value

        let text = try #require(harness.manager.lastTranscriptionText)
        #expect(result == .transcriptionCompleted(text))
        #expect(harness.manager.isSessionActive == !activityEnds)
        #expect(harness.recorder.stopMonitoringCallCount == (activityEnds ? 1 : 0))
    }

    @Test func immediateMicReleaseRetriesAfterTranscriptionWithoutLosingText() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.recorder.stopMonitoringErrors = [NSError(domain: "StopMonitoring", code: 1)]
        harness.transcriptionService.nextResult = TranscriptionProviderResult(
            text: "test phrase",
            languageCode: "en",
            paragraphsText: nil,
            inlineText: nil
        )

        _ = await harness.manager.performStartRecordingCommand()
        let result = await harness.manager.performStopRecordingCommand(releaseMicImmediately: true)

        #expect(result == .completed(harness.manager.lastTranscriptionText ?? ""))
        #expect(harness.manager.lastTranscriptionText != nil)
        #expect(harness.transcriptionService.transcribeCallCount == 1)
        #expect(harness.recorder.stopMonitoringCallCount == 2)
        #expect(harness.manager.isSessionActive == false)
    }

    @Test func repeatedImmediateMicReleaseFailurePreservesSessionTimeout() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }
        let stopMonitoringError = NSError(domain: "StopMonitoring", code: 1)
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.recorder.stopMonitoringErrors = [stopMonitoringError, stopMonitoringError]
        harness.transcriptionService.nextResult = TranscriptionProviderResult(
            text: "test phrase",
            languageCode: "en",
            paragraphsText: nil,
            inlineText: nil
        )

        _ = await harness.manager.performStartRecordingCommand()
        let result = await harness.manager.performStopRecordingCommand(releaseMicImmediately: true)

        #expect(result == .completed(harness.manager.lastTranscriptionText ?? ""))
        #expect(harness.transcriptionService.transcribeCallCount == 1)
        #expect(harness.recorder.stopMonitoringCallCount == 2)
        #expect(harness.manager.isSessionActive)
        #expect(harness.manager.sessionExpirationDate != nil)
    }

    @Test func acceptedCaptureWithMissingModelSurfacesErrorAndSkipsTranscription() async throws {
        let harness = try makeHarness(modelPath: "")
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "should not run", languageCode: "en", paragraphsText: nil, inlineText: nil)
        let initialLastTranscriptionText = harness.manager.lastTranscriptionText

        _ = await harness.manager.performStartRecordingCommand()
        _ = await harness.manager.performStopRecordingCommand()

        #expect(harness.manager.state == .idle)
        #expect(harness.manager.isModelAvailable == false)
        #expect(harness.transcriptionService.transcribeCallCount == 0)
        #expect(harness.manager.lastTranscriptionText == initialLastTranscriptionText)
        #expect(harness.manager.lastErrorMessage == "Whisper model not found in App Group container.")
    }

    @Test func likelyNoSpeechResultDoesNotPublishLastTranscriptionText() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "", languageCode: "en", paragraphsText: nil, inlineText: nil)
        harness.transcriptionService.lastResultWasLikelyNoSpeech = true
        let initialLastTranscriptionText = harness.manager.lastTranscriptionText

        _ = await harness.manager.performStartRecordingCommand()
        _ = await harness.manager.performStopRecordingCommand()
        await settleAsyncManagerWork()

        #expect(harness.manager.lastTranscriptionText == initialLastTranscriptionText)
    }

    @Test func immediatelyDisablesSessionAfterSuccessfulTranscription() async throws {
        let harness = try makeHarness(sessionDisableTiming: .immediately)
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "hello world", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()
        _ = await harness.manager.performStopRecordingCommand()
        await settleAsyncManagerWork()

        #expect(harness.manager.isSessionActive == false)
        #expect(harness.recorder.stopMonitoringCallCount == 1)
        #expect(harness.recorder.lastStopMonitoringKeepAudioSessionActive == false)
    }

    @Test func immediatelyDisablesSessionAfterEmptyOutput() async throws {
        let harness = try makeHarness(sessionDisableTiming: .immediately)
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = emptyOutputCapture()

        _ = await harness.manager.performStartRecordingCommand()
        _ = await harness.manager.performStopRecordingCommand()
        await settleAsyncManagerWork()

        #expect(harness.manager.isSessionActive == false)
        #expect(harness.recorder.stopMonitoringCallCount == 1)
        #expect(harness.recorder.lastStopMonitoringKeepAudioSessionActive == false)
    }

    @Test func immediatelyDisablesSessionAfterMissingModel() async throws {
        let harness = try makeHarness(modelPath: "", sessionDisableTiming: .immediately)
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()

        _ = await harness.manager.performStartRecordingCommand()
        _ = await harness.manager.performStopRecordingCommand()
        await settleAsyncManagerWork()

        #expect(harness.manager.isSessionActive == false)
        #expect(harness.recorder.stopMonitoringCallCount == 1)
        #expect(harness.recorder.lastStopMonitoringKeepAudioSessionActive == false)
    }

    @Test func immediatelyDisablesSessionAfterSuccessfulTranscriptionButKeepsAudioSessionActiveForTTS() async throws {
        let harness = try makeHarness(sessionDisableTiming: .immediately, isTTSPlaybackActive: true)
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "hello world", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()
        _ = await harness.manager.performStopRecordingCommand()
        await settleAsyncManagerWork()

        #expect(harness.manager.isSessionActive == false)
        #expect(harness.recorder.stopMonitoringCallCount == 1)
        #expect(harness.recorder.lastStopMonitoringKeepAudioSessionActive == true)
    }

    @Test func changingDisableTimingWhileActiveAndIdleRearmsTimeout() async throws {
        let harness = try makeHarness(sessionDisableTiming: .fiveMinutes)
        defer { harness.cleanup() }

        await harness.manager.performEnableSessionCommand()
        let originalExpirationDate = try #require(harness.manager.sessionExpirationDate)

        harness.updateSessionDisableTiming(.oneHour)
        await settleAsyncManagerWork()

        let updatedExpirationDate = try #require(harness.manager.sessionExpirationDate)
        #expect(updatedExpirationDate.timeIntervalSince(originalExpirationDate) > 3_000)
    }

    @Test func changingDisableTimingToNeverWhileActiveAndIdleCancelsTimeout() async throws {
        let harness = try makeHarness(sessionDisableTiming: .fiveMinutes)
        defer { harness.cleanup() }

        await harness.manager.performEnableSessionCommand()
        _ = try #require(harness.manager.sessionExpirationDate)

        harness.updateSessionDisableTiming(.never)
        await settleAsyncManagerWork()

        #expect(harness.manager.isSessionActive)
        #expect(harness.manager.sessionExpirationDate == nil)
        #expect(harness.recorder.stopMonitoringCallCount == 0)
    }

    @Test func changingDisableTimingFromNeverToTimedWhileActiveAndIdleRearmsTimeout() async throws {
        let harness = try makeHarness(sessionDisableTiming: .never)
        defer { harness.cleanup() }

        await harness.manager.performEnableSessionCommand()
        #expect(harness.manager.sessionExpirationDate == nil)

        harness.updateSessionDisableTiming(.fiveMinutes)
        await settleAsyncManagerWork()

        #expect(harness.manager.isSessionActive)
        _ = try #require(harness.manager.sessionExpirationDate)
    }

    @Test func changingDisableTimingToImmediatelyWhileActiveAndIdleShutsSessionDown() async throws {
        let harness = try makeHarness(sessionDisableTiming: .fiveMinutes)
        defer { harness.cleanup() }

        await harness.manager.performEnableSessionCommand()
        #expect(harness.manager.isSessionActive == true)

        harness.updateSessionDisableTiming(.immediately)
        await settleAsyncManagerWork()

        #expect(harness.manager.isSessionActive == false)
        #expect(harness.recorder.stopMonitoringCallCount == 1)
        #expect(harness.recorder.lastStopMonitoringKeepAudioSessionActive == false)
    }

    @Test func changingDisableTimingWhileRecordingAppliesAfterUtteranceCompletes() async throws {
        let harness = try makeHarness(sessionDisableTiming: .fiveMinutes)
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "hello world", languageCode: "en", paragraphsText: nil, inlineText: nil)

        await harness.manager.performEnableSessionCommand()
        _ = await harness.manager.performStartRecordingCommand()

        harness.updateSessionDisableTiming(.immediately)
        await settleAsyncManagerWork()

        #expect(harness.manager.state == .recording)
        #expect(harness.manager.isSessionActive == true)
        #expect(harness.recorder.stopMonitoringCallCount == 0)

        _ = await harness.manager.performStopRecordingCommand()
        await settleAsyncManagerWork()

        #expect(harness.manager.isSessionActive == false)
        #expect(harness.recorder.stopMonitoringCallCount == 1)
        #expect(harness.recorder.lastStopMonitoringKeepAudioSessionActive == false)
    }

    @Test func repeatedStartWhileTranscribingIsIgnored() async throws {
        let harness = try makeHarness(serviceShouldSuspend: true)
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "pending result", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()
        let task = Task { await harness.manager.performStopRecordingCommand() }
        await Task.yield()
        await Task.yield()

        #expect(harness.manager.state == .transcribing)
        _ = await harness.manager.performStartRecordingCommand()
        #expect(harness.recorder.startCallCount == 1)

        harness.transcriptionService.resumeSuccess()
        _ = await task.value
    }

    @Test func repeatedStopWhileTranscribingIsIgnored() async throws {
        let harness = try makeHarness(serviceShouldSuspend: true)
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "pending result", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()
        let task = Task { await harness.manager.performStopRecordingCommand() }
        await Task.yield()
        await Task.yield()

        #expect(harness.manager.state == .transcribing)
        _ = await harness.manager.performStopRecordingCommand()
        #expect(harness.recorder.stopCallCount == 1)

        harness.transcriptionService.resumeSuccess()
        _ = await task.value
    }

    @Test func emptyOutputFramesReturnToIdleWithoutTranscribing() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }
        harness.recorder.stoppedCapture = emptyOutputCapture()
        let initialLastTranscriptionText = harness.manager.lastTranscriptionText

        _ = await harness.manager.performStartRecordingCommand()
        _ = await harness.manager.performStopRecordingCommand()
        await settleAsyncManagerWork()

        #expect(harness.manager.state == .idle)
        #expect(harness.transcriptionService.transcribeCallCount == 0)
        #expect(harness.manager.lastTranscriptionText == initialLastTranscriptionText)
    }

    @Test func interruptedCaptureStagesRecoveryAndReturnsToIdle() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        _ = await harness.manager.performStartRecordingCommand()
        harness.recorder.isMonitoring = false

        await harness.manager.handleRecorderInterruptedCapture(acceptedCapture())

        #expect(harness.manager.state == .idle)
        #expect(harness.manager.isSessionActive == false)
        #expect(harness.manager.hasPendingInterruptedCaptureRecovery == true)
        #expect(harness.interruptedCaptureRecoveryStore.load()?.recovery.status == .pending)
    }

    @Test func interruptedCaptureWithNoUsableAudioDoesNotStageRecovery() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        _ = await harness.manager.performStartRecordingCommand()
        harness.recorder.isMonitoring = false

        await harness.manager.handleRecorderInterruptedCapture(emptyOutputCapture())

        #expect(harness.manager.state == .idle)
        #expect(harness.manager.hasPendingInterruptedCaptureRecovery == false)
        #expect(harness.interruptedCaptureRecoveryStore.load() == nil)
    }

    @Test func appDidBecomeActiveRecoversPendingInterruptedCapture() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "recovered phrase", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()
        harness.recorder.isMonitoring = false
        await harness.manager.handleRecorderInterruptedCapture(acceptedCapture())

        await harness.manager.handleAppDidBecomeActive().value

        #expect(harness.transcriptionService.transcribeCallCount == 1)
        #expect(harness.manager.lastTranscriptionText != nil)
        #expect(harness.manager.hasPendingInterruptedCaptureRecovery == false)
        #expect(harness.interruptedCaptureRecoveryStore.load() == nil)
    }

    @Test func deliveredInterruptedCaptureTranscribesImmediatelyAndClearsRecovery() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "partial phrase", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()
        harness.recorder.isMonitoring = false
        await harness.manager.deliverRecorderInterruptedCapture(acceptedCapture())

        #expect(harness.transcriptionService.transcribeCallCount == 1)
        #expect(harness.manager.state == .idle)
        #expect(harness.manager.lastTranscriptionText != nil)
        #expect(harness.manager.hasPendingInterruptedCaptureRecovery == false)
        #expect(harness.interruptedCaptureRecoveryStore.load() == nil)
    }

    @Test func deliveredInterruptedCaptureWithoutModelKeepsPendingRecovery() async throws {
        let harness = try makeHarness(modelPath: "")
        defer { harness.cleanup() }

        _ = await harness.manager.performStartRecordingCommand()
        harness.recorder.isMonitoring = false
        await harness.manager.deliverRecorderInterruptedCapture(acceptedCapture())

        #expect(harness.transcriptionService.transcribeCallCount == 0)
        #expect(harness.manager.state == .idle)
        #expect(harness.manager.hasPendingInterruptedCaptureRecovery == true)
        #expect(harness.interruptedCaptureRecoveryStore.load()?.recovery.status == .pending)
    }

    @Test func appDidBecomeActiveWithoutModelKeepsPendingInterruptedCapture() async throws {
        let harness = try makeHarness(modelPath: "")
        defer { harness.cleanup() }
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "should not run", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()
        harness.recorder.isMonitoring = false
        await harness.manager.handleRecorderInterruptedCapture(acceptedCapture())

        await harness.manager.handleAppDidBecomeActive().value

        #expect(harness.transcriptionService.transcribeCallCount == 0)
        #expect(harness.manager.hasPendingInterruptedCaptureRecovery == true)
        #expect(harness.interruptedCaptureRecoveryStore.load()?.recovery.status == .pending)
    }

    @Test func interruptedCaptureLeftTranscribingIsRecoveredOnActivation() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "recovered phrase", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()
        harness.recorder.isMonitoring = false
        await harness.manager.handleRecorderInterruptedCapture(acceptedCapture())
        try harness.interruptedCaptureRecoveryStore.updateStatus(.transcribing)

        await harness.manager.handleAppDidBecomeActive().value

        #expect(harness.transcriptionService.transcribeCallCount == 1)
        #expect(harness.manager.hasPendingInterruptedCaptureRecovery == false)
        #expect(harness.interruptedCaptureRecoveryStore.recovery() == nil)
    }

    @Test func failedInterruptedCaptureRecoveryIsKeptAndNotRetriedOnActivation() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()
        harness.recorder.isMonitoring = false
        await harness.manager.deliverRecorderInterruptedCapture(acceptedCapture())
        await harness.manager.handleAppDidBecomeActive().value

        #expect(harness.transcriptionService.transcribeCallCount == 1)
        #expect(harness.manager.state == .idle)
        #expect(harness.manager.hasPendingInterruptedCaptureRecovery == true)
        #expect(harness.interruptedCaptureRecoveryStore.recovery()?.status == .failed)
        #expect(harness.interruptedCaptureRecoveryStore.recovery()?.failureReason != nil)
    }

    @Test func dictionaryPromptRefreshesWhenPipelineRuns() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        try harness.dictionaryStore.add(phrase: "cueit")
        await settleAsyncManagerWork()

        #expect(harness.transcriptionService.lastUpdatedPrompt == nil)

        harness.recorder.stoppedCapture = acceptedCapture()
        harness.transcriptionService.nextResult = TranscriptionProviderResult(text: "cueit launched", languageCode: "en", paragraphsText: nil, inlineText: nil)

        _ = await harness.manager.performStartRecordingCommand()
        _ = await harness.manager.performStopRecordingCommand()
        await settleAsyncManagerWork()

        #expect(harness.transcriptionService.lastUpdatedPrompt?.lowercased().contains("cueit") == true)
        #expect(harness.transcriptionService.lastUseDictionaryHintPrompt == true)
    }

    private func makeHarness(
        modelPath: String? = nil,
        serviceShouldSuspend: Bool = false,
        capsLockEnabled: Bool = false,
        sessionDisableTiming: SessionDisableTiming? = nil,
        isTTSPlaybackActive: Bool = false,
        sessionPolicy: SessionPolicy = .default
    ) throws -> ManagerHarness {
        let tempRootURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("TranscriptionManagerTests.\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRootURL, withIntermediateDirectories: true)
        let recorder = StubAudioRecorder()
        let transcriptionService = StubDictationService(shouldSuspend: serviceShouldSuspend)
        let dictionaryBase = tempRootURL.appendingPathComponent("Dictionary", isDirectory: true)
        let resolvedModelPath: String?
        if let modelPath {
            resolvedModelPath = modelPath.isEmpty ? nil : modelPath
        } else {
            let modelURL = tempRootURL.appendingPathComponent("stub-model.bin")
            try Data("stub-model".utf8).write(to: modelURL)
            resolvedModelPath = modelURL.path
        }
        let dictionaryStore = DictionaryStore(fileManager: .default, baseDirectoryURL: dictionaryBase)
        let postProcessor = TranscriptionPostProcessor()
        let keyboardBridge = KeyVoxKeyboardBridge()
        let interruptedCaptureRecoveryStore = InterruptedCaptureRecoveryStore(
            fileManager: .default,
            recoveryURLProvider: {
                tempRootURL.appendingPathComponent("interrupted-capture.plist")
            }
        )
        let defaultsSuiteName = "TranscriptionManagerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: defaultsSuiteName)!
        defaults.removePersistentDomain(forName: defaultsSuiteName)
        let sessionDisableTimingSubject = sessionDisableTiming.map { timing in
            CurrentValueSubject<SessionDisableTiming, Never>(timing)
        }
        let weeklyWordStatsStore = WeeklyWordStatsStore(
            defaults: defaults,
            now: { Date(timeIntervalSince1970: 0) },
            installationIDGenerator: { "test-device" }
        )
        let manager = TranscriptionManager(
            recorder: recorder,
            transcriptionService: transcriptionService,
            dictionaryStore: dictionaryStore,
            weeklyWordStatsStore: weeklyWordStatsStore,
            postProcessor: postProcessor,
            keyboardBridge: keyboardBridge,
            interruptedCaptureRecoveryStore: interruptedCaptureRecoveryStore,
            modelPathProvider: { resolvedModelPath },
            capsLockEnabledProvider: { capsLockEnabled },
            sessionDisableTimingProvider: sessionDisableTimingSubject.map { subject in
                { subject.value }
            },
            isTTSPlaybackActiveProvider: { isTTSPlaybackActive },
            sessionDisableTimingPublisher: sessionDisableTimingSubject?.eraseToAnyPublisher() ?? Empty().eraseToAnyPublisher(),
            sessionPolicy: sessionPolicy
        )

        return ManagerHarness(
            manager: manager,
            recorder: recorder,
            transcriptionService: transcriptionService,
            dictionaryStore: dictionaryStore,
            weeklyWordStatsStore: weeklyWordStatsStore,
            interruptedCaptureRecoveryStore: interruptedCaptureRecoveryStore,
            sessionDisableTimingSubject: sessionDisableTimingSubject,
            tempRootURL: tempRootURL,
            defaultsSuiteName: defaultsSuiteName
        )
    }

    private func acceptedCapture() -> StoppedCapture {
        StoppedCaptureProcessor.process(
            snapshot: Array(repeating: Float(0.2), count: 4_000),
            captureDuration: 1.0,
            maxActiveSignalRunDuration: 0.5,
            gapRemovalRMSThreshold: 0.0023,
            lowConfidenceRMSCutoff: 0.0032,
            trueSilenceWindowRMSThreshold: 0.0018,
            normalizationTargetPeak: 0.9,
            normalizationMaxGain: 3.0
        )
    }

    private func rejectedCapture() -> StoppedCapture {
        StoppedCaptureProcessor.process(
            snapshot: Array(repeating: Float(0.00001), count: 4_000),
            captureDuration: 1.0,
            maxActiveSignalRunDuration: 0.1,
            gapRemovalRMSThreshold: 0.0023,
            lowConfidenceRMSCutoff: 0.0032,
            trueSilenceWindowRMSThreshold: 0.0018,
            normalizationTargetPeak: 0.9,
            normalizationMaxGain: 3.0
        )
    }

    private func emptyOutputCapture() -> StoppedCapture {
        let classification = AudioCaptureClassifier.classify(
            snapshot: Array(repeating: Float(0.2), count: 4_000),
            speechOnly: [],
            captureDuration: 1.0,
            maxActiveSignalRunDuration: 0.1,
            lowConfidenceRMSCutoff: 0.0032,
            trueSilenceWindowRMSThreshold: 0.0018
        )

        return StoppedCapture(
            snapshot: Array(repeating: Float(0.2), count: 4_000),
            outputFrames: [],
            classification: classification,
            captureDuration: 1.0,
            maxActiveSignalRunDuration: 0.1
        )
    }

    private func settleAsyncManagerWork() async {
        for _ in 0..<5 {
            await Task.yield()
        }
    }

    private func waitForManagerState(
        _ manager: TranscriptionManager,
        toBe expectedState: TranscriptionManager.State
    ) async {
        for _ in 0..<20 {
            if manager.state == expectedState {
                return
            }
            await Task.yield()
        }
    }
}

@MainActor
private final class ShortcutLiveActivityProbe: ShortcutRecordingActivityCoordinating {
    var isLiveActivityActive = true

    func prepareForAudioRecordingIntent() async throws {}

    func completeAudioRecordingIntentStart(
        recordingStarted: Bool,
        isSessionActive: Bool,
        sessionDisablePending: Bool
    ) async {}
}

@MainActor
private final class ManagerHarness {
    let manager: TranscriptionManager
    let recorder: StubAudioRecorder
    let transcriptionService: StubDictationService
    let dictionaryStore: DictionaryStore
    let weeklyWordStatsStore: WeeklyWordStatsStore
    let interruptedCaptureRecoveryStore: InterruptedCaptureRecoveryStore
    let sessionDisableTimingSubject: CurrentValueSubject<SessionDisableTiming, Never>?
    let tempRootURL: URL
    let defaultsSuiteName: String

    init(
        manager: TranscriptionManager,
        recorder: StubAudioRecorder,
        transcriptionService: StubDictationService,
        dictionaryStore: DictionaryStore,
        weeklyWordStatsStore: WeeklyWordStatsStore,
        interruptedCaptureRecoveryStore: InterruptedCaptureRecoveryStore,
        sessionDisableTimingSubject: CurrentValueSubject<SessionDisableTiming, Never>?,
        tempRootURL: URL,
        defaultsSuiteName: String
    ) {
        self.manager = manager
        self.recorder = recorder
        self.transcriptionService = transcriptionService
        self.dictionaryStore = dictionaryStore
        self.weeklyWordStatsStore = weeklyWordStatsStore
        self.interruptedCaptureRecoveryStore = interruptedCaptureRecoveryStore
        self.sessionDisableTimingSubject = sessionDisableTimingSubject
        self.tempRootURL = tempRootURL
        self.defaultsSuiteName = defaultsSuiteName
    }

    func updateSessionDisableTiming(_ timing: SessionDisableTiming) {
        sessionDisableTimingSubject?.send(timing)
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: tempRootURL)
        UserDefaults(suiteName: defaultsSuiteName)?.removePersistentDomain(forName: defaultsSuiteName)
    }
}

@MainActor
private final class StubAudioRecorder: AudioRecording {
    var isRecording = false
    var isMonitoring = false
    var currentCaptureDeviceName = "iPhone Microphone"
    var currentCaptureDuration: TimeInterval = 0
    var hasMeaningfulSpeechInCurrentCapture = false
    var timeSinceLastMeaningfulSpeech: TimeInterval?
    var lastCaptureWasAbsoluteSilence = false
    var lastCaptureHadActiveSignal = true
    var lastCaptureWasLikelySilence = false
    var lastCaptureWasLongTrueSilence = false
    var lastCaptureDuration: TimeInterval = 1.0
    var maxActiveSignalRunDuration: TimeInterval = 0.5
    var startCallCount = 0
    var stopCallCount = 0
    var enableMonitoringCallCount = 0
    var ensureEngineRunningCallCount = 0
    var stopMonitoringCallCount = 0
    var lastStopMonitoringKeepAudioSessionActive: Bool?
    var cancelCurrentUtteranceCallCount = 0
    var startError: Error?
    var enableMonitoringError: Error?
    var stopMonitoringErrors: [Error] = []
    var stoppedCapture = StoppedCaptureProcessor.process(
        snapshot: Array(repeating: Float(0.2), count: 4_000),
        captureDuration: 1.0,
        maxActiveSignalRunDuration: 0.5,
        gapRemovalRMSThreshold: 0.0023,
        lowConfidenceRMSCutoff: 0.0032,
        trueSilenceWindowRMSThreshold: 0.0018,
        normalizationTargetPeak: 0.9,
        normalizationMaxGain: 3.0
    )

    func enableMonitoring() async throws {
        enableMonitoringCallCount += 1
        if let enableMonitoringError {
            throw enableMonitoringError
        }
        isMonitoring = true
    }

    func repairMonitoringAfterPlayback() async throws {
        enableMonitoringCallCount += 1
        if let enableMonitoringError {
            throw enableMonitoringError
        }
        isMonitoring = true
    }

    func startRecording() async throws {
        startCallCount += 1
        if let startError {
            throw startError
        }
        isMonitoring = true
        isRecording = true
        currentCaptureDuration = 0
        hasMeaningfulSpeechInCurrentCapture = false
        timeSinceLastMeaningfulSpeech = nil
    }

    func stopRecording() async -> StoppedCapture {
        stopCallCount += 1
        isRecording = false
        lastCaptureWasAbsoluteSilence = stoppedCapture.classification.isAbsoluteSilence
        lastCaptureHadActiveSignal = stoppedCapture.classification.hadActiveSignal
        lastCaptureWasLikelySilence = stoppedCapture.classification.shouldRejectLikelySilence
        lastCaptureWasLongTrueSilence = stoppedCapture.classification.isLongTrueSilence
        lastCaptureDuration = stoppedCapture.captureDuration
        maxActiveSignalRunDuration = stoppedCapture.maxActiveSignalRunDuration
        return stoppedCapture
    }

    func ensureEngineRunning() async throws {
        ensureEngineRunningCallCount += 1
        isMonitoring = true
    }

    func stopMonitoring(keepAudioSessionActive: Bool) async throws {
        stopMonitoringCallCount += 1
        lastStopMonitoringKeepAudioSessionActive = keepAudioSessionActive
        if !stopMonitoringErrors.isEmpty {
            throw stopMonitoringErrors.removeFirst()
        }
        isMonitoring = false
    }

    func cancelCurrentUtterance() {
        cancelCurrentUtteranceCallCount += 1
        isRecording = false
        currentCaptureDuration = 0
        hasMeaningfulSpeechInCurrentCapture = false
        timeSinceLastMeaningfulSpeech = nil
    }
}

@MainActor
private final class StubDictationService: DictationProvider {
    private var continuation: CheckedContinuation<Void, Never>?
    private var pendingResume = false
    private let shouldSuspend: Bool

    var isTranscribing = false
    var lastResultWasLikelyNoSpeech = false
    var isModelReady = true
    var warmupCallCount = 0
    var cancelCallCount = 0
    var transcribeCallCount = 0
    var nextResult: TranscriptionProviderResult?
    var lastUpdatedPrompt: String?
    var lastUseDictionaryHintPrompt: Bool?
    var lastEnableAutoParagraphs: Bool?
    var lastAudioFrames: [Float] = []

    init(shouldSuspend: Bool = false) {
        self.shouldSuspend = shouldSuspend
    }

    func warmup() {
        warmupCallCount += 1
    }

    func unloadModel() {}

    func cancelTranscription() {
        cancelCallCount += 1
    }

    func updateDictionaryHintPrompt(_ prompt: String) {
        lastUpdatedPrompt = prompt
    }

    func transcribe(
        audioFrames: [Float],
        useDictionaryHintPrompt: Bool,
        enableAutoParagraphs: Bool,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    ) {
        transcribeCallCount += 1
        lastAudioFrames = audioFrames
        lastUseDictionaryHintPrompt = useDictionaryHintPrompt
        lastEnableAutoParagraphs = enableAutoParagraphs

        let finish = {
            completion(self.nextResult)
        }

        if shouldSuspend {
            Task { @MainActor in
                await self.waitForResume()
                finish()
            }
        } else {
            finish()
        }
    }

    func resumeSuccess() {
        guard let continuation else {
            pendingResume = true
            return
        }

        self.continuation = nil
        pendingResume = false
        continuation.resume()
    }

    private func waitForResume() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            if pendingResume {
                pendingResume = false
                continuation.resume()
                return
            }
            self.continuation = continuation
        }
    }
}
