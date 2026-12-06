import AVFoundation
import Foundation
import UIKit

extension TTSManager {
    private var shouldExposeFinishedReplaySystemPlayback: Bool {
        state == .finished
            && shouldExposeFinishedSystemPlayback
            && hasReplayablePlayback
            && lastReplayableRequest != nil
    }

    /// Whether Speak offers its playback in the system controls. A play command that arrives
    /// while it does not, such as one an accessory sends on connecting after Speak stopped, is
    /// ignored.
    private var isOfferingSystemPlayback: Bool {
        state == .playing || shouldExposeFinishedReplaySystemPlayback
    }

    func configureSystemPlaybackController() {
        systemPlaybackController?.onPlay = { [weak self] in
            self?.handleSystemPlayCommand()
        }
        systemPlaybackController?.onPause = { [weak self] in
            self?.handleSystemPauseCommand()
        }
        systemPlaybackController?.onTogglePlayPause = { [weak self] in
            self?.handleSystemTogglePlayPauseCommand()
        }
        systemPlaybackController?.onSeekToTime = { [weak self] time in
            self?.handleSystemSeekCommand(time)
        }
        refreshSystemPlaybackControls()
    }

    func refreshSystemPlaybackControls() {
        guard let systemPlaybackController else { return }
        guard isOfferingSystemPlayback else {
            clearSystemPlaybackControlsIfNeeded(reason: "state=\(state.rawValue)")
            systemPlaybackController.clear()
            return
        }

        let isReplayTransport =
            isReplayingCachedPlayback
            || pausedReplaySampleOffset != nil
            || shouldExposeFinishedReplaySystemPlayback
        guard let displayText = currentPlaybackDisplayText,
              displayText.isEmpty == false else {
            clearSystemPlaybackControlsIfNeeded(reason: "no playback display text was available")
            systemPlaybackController.clear()
            return
        }

        lastSystemPlaybackClearReason = nil
        let elapsedSeconds = currentSystemPlaybackElapsedSeconds(isReplayTransport: isReplayTransport)
        let durationSeconds = isReplayTransport ? currentSystemReplayDurationSeconds : nil
        systemPlaybackController.update(
            displayText: displayText,
            voiceName: currentSystemPlaybackVoiceName,
            isPlaying: state == .playing && isPlaybackPaused == false,
            isReplay: isReplayTransport,
            elapsedSeconds: elapsedSeconds,
            durationSeconds: durationSeconds
        )
    }

    private func clearSystemPlaybackControlsIfNeeded(reason: String) {
        guard lastSystemPlaybackClearReason != reason else { return }
        lastSystemPlaybackClearReason = reason
        Self.log("System playback controls cleared because \(reason)")
    }

    private var currentSystemPlaybackVoiceName: String? {
        let voiceID = activeRequest?.voiceID ?? lastReplayableRequest?.voiceID
        guard let voiceID,
              let voice = AppSettingsStore.TTSVoice(rawValue: voiceID) else {
            return nil
        }
        return voice.displayName
    }

    private func handleSystemPlayCommand() {
        Self.log(
            "Handling system play command state=\(state.rawValue) paused=\(isPlaybackPaused) replaying=\(isReplayingCachedPlayback) pausedReplayOffset=\(pausedReplaySampleOffset.map(String.init) ?? "nil")"
        )
        guard isOfferingSystemPlayback else {
            Self.log("Ignoring system play command because Speak is not offering system playback.")
            return
        }
        if isPlaybackPaused {
            resumePlayback()
            return
        }

        guard state != .playing, hasReplayablePlayback else { return }
        replayLastPlayback()
    }

    private func handleSystemPauseCommand() {
        Self.log(
            "Handling system pause command state=\(state.rawValue) paused=\(isPlaybackPaused) replaying=\(isReplayingCachedPlayback)"
        )
        guard state == .playing, isPlaybackPaused == false else { return }

        let isBackgroundLiveGeneration =
            UIApplication.shared.applicationState != .active
            && isReplayingCachedPlayback == false
        if isBackgroundLiveGeneration {
            beginBackgroundTaskIfNeeded()
            engine.requestBackgroundContinuationImmediately()
            Task {
                await engine.prepareForBackgroundContinuation()
            }
        }

        pausePlayback()
    }

    private func handleSystemTogglePlayPauseCommand() {
        Self.log(
            "Handling system togglePlayPause command state=\(state.rawValue) paused=\(isPlaybackPaused) replaying=\(isReplayingCachedPlayback)"
        )
        if state == .playing {
            if isPlaybackPaused {
                handleSystemPlayCommand()
            } else {
                handleSystemPauseCommand()
            }
            return
        }

        handleSystemPlayCommand()
    }

    private func handleSystemSeekCommand(_ time: TimeInterval) {
        let isReplayTransport = isReplayingCachedPlayback || pausedReplaySampleOffset != nil
        let replayDurationSeconds = currentSystemReplayDurationSeconds
        guard isReplayTransport, replayDurationSeconds > 0 else { return }

        let progress = min(max(0, time / replayDurationSeconds), 1)
        Self.log(
            "Handling system seek command time=\(String(format: "%.2f", time)) progress=\(String(format: "%.3f", progress)) paused=\(isPlaybackPaused) replaying=\(isReplayingCachedPlayback) pausedReplayOffset=\(pausedReplaySampleOffset.map(String.init) ?? "nil")"
        )
        seekReplay(toProgress: progress)
        refreshSystemPlaybackControls()
    }

    private var currentSystemReplayDurationSeconds: Double {
        let coordinatorDuration = replayDurationSeconds
        guard coordinatorDuration > 0 else {
            let sampleCount = playbackCoordinator.replayablePlaybackSampleCount
            guard sampleCount > 0 else { return 0 }
            return Double(sampleCount) / playbackCoordinator.playbackFormat.sampleRate
        }
        return coordinatorDuration
    }

    private func currentSystemPlaybackElapsedSeconds(isReplayTransport: Bool) -> Double {
        let coordinatorElapsed = playbackCoordinator.currentPlaybackSeconds
        guard isReplayTransport else { return coordinatorElapsed }
        guard shouldExposeFinishedReplaySystemPlayback == false else { return 0 }
        guard isPlaybackPaused, let pausedReplaySampleOffset else { return coordinatorElapsed }
        guard coordinatorElapsed == 0 else { return coordinatorElapsed }

        let duration = currentSystemReplayDurationSeconds
        guard duration > 0 else { return coordinatorElapsed }

        let sampleOffsetSeconds = Double(pausedReplaySampleOffset) / playbackCoordinator.playbackFormat.sampleRate
        let progressSeconds = min(max(0, playbackProgress * duration), duration)
        return max(sampleOffsetSeconds, progressSeconds)
    }
}
