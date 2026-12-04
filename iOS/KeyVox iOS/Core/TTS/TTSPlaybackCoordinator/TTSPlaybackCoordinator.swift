import AVFoundation
import Foundation
import KeyVoxTTS
import UIKit

protocol TTSPlaybackAudioSessionControlling: AnyObject {
    var currentOutputPortTypes: [AVAudioSession.Port] { get }
    /// The length of one render period of the audio output.
    var ioBufferDuration: TimeInterval { get }

    func setCategory(
        _ category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        policy: AVAudioSession.RouteSharingPolicy,
        options: AVAudioSession.CategoryOptions
    ) throws

    func setCategory(
        _ category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        options: AVAudioSession.CategoryOptions
    ) throws

    func overrideOutputAudioPort(_ portOverride: AVAudioSession.PortOverride) throws
    func setAllowHapticsAndSystemSoundsDuringRecording(_ inValue: Bool) throws
    func setActive(_ active: Bool, options: AVAudioSession.SetActiveOptions) throws

    /// Whether activation and deactivation finish on the session's own time, through the
    /// asynchronous calls below, instead of before `setActive` returns.
    var activatesAsynchronously: Bool { get }
    func activateAsynchronously() async throws
    func deactivateAsynchronously(notifyOthers: Bool) async throws
}

extension TTSPlaybackAudioSessionControlling {
    var activatesAsynchronously: Bool { false }

    func activateAsynchronously() async throws {
        try setActive(true, options: [])
    }

    func deactivateAsynchronously(notifyOthers: Bool) async throws {
        try setActive(false, options: notifyOthers ? [.notifyOthersOnDeactivation] : [])
    }
}

extension AVAudioSession: TTSPlaybackAudioSessionControlling {
    var currentOutputPortTypes: [AVAudioSession.Port] {
        currentRoute.outputs.map(\.portType)
    }
}

@MainActor
final class TTSPlaybackCoordinator {
    enum AudioSessionMode {
        case playback
        case playbackWhilePreservingRecording
    }

    var onPlaybackStarted: (() -> Void)?
    var onPlaybackFinished: (() -> Void)?
    var onPlaybackCancelled: (() -> Void)?
    var onPlaybackFailed: ((Error) -> Void)?
    var onPlaybackPaused: (() -> Void)?
    var onPlaybackResumed: (() -> Void)?
    var onPreparationCompleted: (() -> Void)?
    var onPreparationProgress: ((Int, Int, Bool) -> Void)?
    var onPlaybackProgressChanged: ((Double) -> Void)?
    var onBackgroundSafetyChanged: ((Double, Bool) -> Void)?
    var onReplayablePlaybackReady: (() -> Void)?

    let audioEngine = AVAudioEngine()
    let playerNode = AVAudioPlayerNode()
    let playbackFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: 24_000,
        channels: 1,
        interleaved: false
    )!

    var playbackTask: Task<Void, Never>?
    var queuedBufferCount = 0
    var queuedSampleCount = 0
    var isFinishing = false
    var didStartPlayback = false
    var pendingStartBuffers: [AVAudioPCMBuffer] = []
    var isBackgroundTransitionArmed = false
    var totalGeneratedSampleCount = 0
    var completedSegmentCount = 0
    var completedChunkCountBeforeStart = 0
    var hasBufferedIntoNextChunk = false
    var activeRequiredStartSampleCount = 0
    var activeSilentStartSampleCount = 0
    var scheduledMeterUpdates: [DispatchWorkItem] = []
    var audioSessionMode: AudioSessionMode = .playback
    var isWaitingForResumeBuffer = false
    var lastObservedChunkCount = 1
    var lastObservedRemainingEstimatedSamples = 0
    var totalScheduledSampleCount = 0
    var totalEstimatedPlaybackSampleCount = 0
    var isPaused = false
    var activePlaybackSamples: [Float] = []
    var replayablePlaybackSamples: [Float] = []
    var isReplayingCachedAudio = false
    var replayStartSampleOffset = 0
    var replayPausedSampleOffset = 0
    var playbackProgressDisplayLink: CADisplayLink?
    var backgroundPlaybackProgressTimer: Timer?
    var playbackSessionID = UUID()
    var isBackgroundSafeState = false
    var hasObservedBackgroundSafeCompute = false
    /// The synthesis keeps the GPU in the background, so it never slows to the CPU-only models.
    var synthesisKeepsSpeedInBackground = false
    /// The compute costs this request's frames have reported, which decide when playback of such
    /// a synthesis may start.
    var synthesisComputeMeter = TTSSynthesisComputeMeter()
    /// Measures such a synthesis's pace batch by batch.
    var liveSeekPaceMeter = TTSLiveSeekPaceMeter()
    /// The longest wait for audio still ahead at the pace the latest measured batch of such a
    /// synthesis showed.
    var liveSeekCurrentLongestWaitSampleCount = 0
    /// The sample of the generated audio that live playback counts on from: the start, or where
    /// the latest live seek landed.
    var liveSeekBaseSampleOffset = 0
    /// The latest seek that running playback handed over to, until the player node stops.
    var seekHandover: TTSSeekHandover?
    /// Running playback is fading out to silence, so nothing more is scheduled until it halts.
    var isFadingOut = false
    /// What halts playback once the fade-out of a pause or a stop has played.
    var pendingFadeOutCompletion: (() -> Void)?
    var pendingFadeOutTask: Task<Void, Never>?
    /// A resume is waiting for the fade-out of the pause before it; a pause or a stop in the
    /// meantime calls it off.
    var isResumeAwaitingFadeOut = false
    /// The latest replay start waiting for a fade-out; a later start or a stop calls it off.
    var replayAwaitingFadeOutID: UUID?
    /// Tells the buffers scheduled since the latest seek apart from the ones it replaced.
    var scheduledBufferGenerationID = UUID()
    var hasConfiguredAudioGraph = false
    var hasHandedOffPausedPlaybackSession = false
    var hasActivatedAudioSession = false
    /// The latest audio session operation; the next one runs once it has finished.
    var audioSessionOperationTail: Task<Void, Never>?
    var configuredAudioSessionMode: AudioSessionMode?
    var overrideIsPlayerNodePlaying: Bool?
    var overrideRunningPlayerSampleTime: AVAudioFramePosition?
    let audioSession: any TTSPlaybackAudioSessionControlling
    let preferBuiltInMicrophoneProvider: () -> Bool

    /// The length of each buffer that kept samples are scheduled in, when replay or a live seek
    /// plays them again.
    var keptSamplesBufferSampleCount: Int {
        Int(playbackFormat.sampleRate * 0.5)
    }

    var hasReplayablePlayback: Bool {
        !replayablePlaybackSamples.isEmpty
    }

    var isReplayingCachedPlayback: Bool {
        isReplayingCachedAudio
    }

    var replayablePlaybackSampleCount: Int {
        replayablePlaybackSamples.count
    }

    var canContinueBackgroundPlayback: Bool {
        guard didStartPlayback else { return false }
        if isReplayingCachedAudio {
            return true
        }
        return isBackgroundSafeState && hasObservedBackgroundSafeCompute
    }

    var backgroundSafetyProgress: Double {
        guard didStartPlayback else { return 0 }
        guard synthesisKeepsSpeedInBackground == false else { return 1 }
        let requiredSamples = backgroundContinuationBufferedSampleCount(
            for: lastObservedChunkCount,
            remainingEstimatedSamples: lastObservedRemainingEstimatedSamples
        )
        guard requiredSamples > 0 else { return 0 }
        return min(1, max(0, Double(queuedSampleCount) / Double(requiredSamples)))
    }

    var canPausePlayback: Bool {
        // A resume still waiting for a fade-out can be called off by a pause.
        didStartPlayback
            && (isResumeAwaitingFadeOut || ((overrideIsPlayerNodePlaying ?? playerNode.isPlaying) && !isPaused))
    }

    var canResumePlayback: Bool {
        didStartPlayback && isPaused
    }

    init(
        audioSession: any TTSPlaybackAudioSessionControlling = AVAudioSession.sharedInstance(),
        preferBuiltInMicrophoneProvider: @escaping () -> Bool = { true }
    ) {
        self.audioSession = audioSession
        self.preferBuiltInMicrophoneProvider = preferBuiltInMicrophoneProvider
    }

    func configureAudioGraphIfNeeded() {
        guard hasConfiguredAudioGraph == false else { return }
        // Keep the graph lazy so cold launch does not interrupt external media playback.
        audioEngine.attach(playerNode)
        audioEngine.connect(playerNode, to: audioEngine.mainMixerNode, format: playbackFormat)
        hasConfiguredAudioGraph = true
    }

    func prepareForForegroundPlayback() {
        isBackgroundTransitionArmed = false
        if didStartPlayback && isPaused == false {
            startPlaybackProgressTimer()
        }
        notifyBackgroundSafetyChanged()
    }

    func setAudioSessionMode(_ mode: AudioSessionMode) {
        audioSessionMode = mode
        Self.log("Audio session mode set to \(String(describing: mode)).")
    }

    func prepareForBackgroundTransition() {
        guard didStartPlayback else {
            isBackgroundTransitionArmed = true
            return
        }

        isBackgroundTransitionArmed = true
    }

    func didEnterBackground() {
        guard isBackgroundTransitionArmed else { return }
        if didStartPlayback && isPaused == false {
            startPlaybackProgressTimer()
        }
    }

    static func log(_ message: String) {
        #if DEBUG
        NSLog("[TTSPlaybackCoordinator] %@", message)
        #endif
    }
}
