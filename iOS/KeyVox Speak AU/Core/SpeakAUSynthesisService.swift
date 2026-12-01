import Foundation
import KeyVoxTTS

/// Owns this process's PocketTTS runtime: loads it with the GPU model set only, warms it up,
/// runs one request at a time, and keeps each request's frames until the app polls for them.
/// The app's messages arrive on several threads, so every state change happens under one lock.
final class SpeakAUSynthesisService: @unchecked Sendable {
    static let shared = SpeakAUSynthesisService()

    struct Preparation {
        let state: SpeakAUContract.PreparationState
        let secondsPerFrame: Double?
        let failure: SpeakAUContract.Failure?
        let failureMessage: String?
    }

    struct PollResult {
        let frames: [KeyVoxTTSAudioFrame]
        let isDone: Bool
        let failure: SpeakAUContract.Failure?
        let failureMessage: String?
    }

    private final class Request {
        let id: String
        var task: Task<Void, Never>?
        var frames: [KeyVoxTTSAudioFrame] = []
        var isDone = false
        var failure: SpeakAUContract.Failure?
        var failureMessage: String?

        init(id: String) {
            self.id = id
        }
    }

    private let condition = NSCondition()
    // Changed only under `condition`.
    private var runtime: KeyVoxPocketTTSRuntime?
    private var runtimeAssetRootURL: URL?
    private var preparation: Preparation?
    private var preparedVoiceID: String?
    private var preparationTask: Task<Void, Never>?
    private var request: Request?
    /// Bumped by every unload, so work started before it cannot report into the state after it.
    private var runtimeGeneration = 0
    private let memoryPressureSource: DispatchSourceMemoryPressure

    private init() {
        memoryPressureSource = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: .global(qos: .utility)
        )
        memoryPressureSource.setEventHandler { [weak self] in
            self?.releaseModelsUnderMemoryPressure()
        }
        memoryPressureSource.resume()
        SpeakAUBenchmarkLog.installPackageHandler()
    }

    /// Starts loading the models, and with a voice also loading and warming up the voice, unless
    /// that is ready or already loading, then waits up to `waitMilliseconds` for it to finish.
    func prepare(assetRootURL: URL, voiceID: String?, waitMilliseconds: Int) -> Preparation {
        condition.lock()
        defer { condition.unlock() }

        let runtime = runtimeLocked(assetRootURL: assetRootURL)
        let isReady = preparation?.state == .ready && (voiceID == nil || preparedVoiceID == voiceID)
        if isReady == false, preparationTask == nil {
            let voice = voiceID.flatMap(KeyVoxTTSVoice.init(rawValue:))
            guard voiceID == nil || voice != nil else {
                return Preparation(state: .failed, secondsPerFrame: nil, failure: .notInstalled, failureMessage: nil)
            }
            let generation = runtimeGeneration
            let previousSecondsPerFrame = preparation?.secondsPerFrame
            preparation = Preparation(state: .preparing, secondsPerFrame: nil, failure: nil, failureMessage: nil)
            if voiceID != nil {
                preparedVoiceID = voiceID
            }
            SpeakAUBenchmarkLog.write("prepare begin voice=\(voiceID ?? "none")")
            preparationTask = Task.detached(priority: .userInitiated) { [self] in
                let result: Preparation
                do {
                    var secondsPerFrame = previousSecondsPerFrame
                    if let voice {
                        secondsPerFrame = try await runtime.warmUp(voice: voice).secondsPerFrame
                    } else {
                        try await runtime.prepareIfNeeded()
                    }
                    result = Preparation(state: .ready, secondsPerFrame: secondsPerFrame, failure: nil, failureMessage: nil)
                } catch {
                    result = Preparation(
                        state: .failed,
                        secondsPerFrame: nil,
                        failure: .engineFailed,
                        failureMessage: error.localizedDescription
                    )
                }
                SpeakAUBenchmarkLog.write("prepare end state=\(result.state.rawValue) secondsPerFrame=\(result.secondsPerFrame ?? -1) mem=\(SpeakAUBenchmarkLog.footprintMegabytes())")
                finishPreparation(result, generation: generation)
            }
        }

        let deadline = Date().addingTimeInterval(Double(waitMilliseconds) / 1_000)
        while preparation?.state == .preparing, condition.wait(until: deadline) {}
        return preparation ?? Preparation(state: .failed, secondsPerFrame: nil, failure: .requestNotRunning, failureMessage: nil)
    }

    /// Starts synthesizing a request, replacing any request still running.
    func synthesize(
        assetRootURL: URL,
        requestID: String,
        text: String,
        voiceID: String,
        fastModeEnabled: Bool,
        startingChunkIndex: Int
    ) -> Bool {
        guard let voice = KeyVoxTTSVoice(rawValue: voiceID) else { return false }
        condition.lock()
        defer { condition.unlock() }
        let runtime = runtimeLocked(assetRootURL: assetRootURL)

        request?.task?.cancel()
        let request = Request(id: requestID)
        self.request = request
        SpeakAUBenchmarkLog.write("synthesize begin chars=\(text.count) fast=\(fastModeEnabled) startingChunk=\(startingChunkIndex)")
        request.task = Task.detached(priority: .userInitiated) { [self] in
            do {
                let stream = try await runtime.synthesizeStreaming(
                    text: text,
                    voice: voice,
                    fastModeEnabled: fastModeEnabled,
                    startingChunkIndex: startingChunkIndex
                )
                for try await frame in stream {
                    try Task.checkCancellation()
                    deliver(frame, to: request)
                }
                try Task.checkCancellation()
                finish(request, failure: nil, failureMessage: nil)
            } catch is CancellationError {
                finish(request, failure: .cancelled, failureMessage: nil)
            } catch {
                finish(request, failure: .engineFailed, failureMessage: error.localizedDescription)
            }
        }
        return true
    }

    /// The request's frames made since the last poll, waiting up to `waitMilliseconds` for one.
    func poll(requestID: String, waitMilliseconds: Int) -> PollResult {
        condition.lock()
        defer { condition.unlock() }
        guard let request, request.id == requestID else {
            return PollResult(frames: [], isDone: true, failure: .requestNotRunning, failureMessage: nil)
        }

        let deadline = Date().addingTimeInterval(Double(waitMilliseconds) / 1_000)
        while request.frames.isEmpty, request.isDone == false, condition.wait(until: deadline) {}
        let frames = request.frames
        request.frames = []
        return PollResult(
            frames: frames,
            isDone: request.isDone,
            failure: request.failure,
            failureMessage: request.failureMessage
        )
    }

    func cancel(requestID: String) {
        condition.lock()
        defer { condition.unlock() }
        guard let request, request.id == requestID else { return }
        request.task?.cancel()
    }

    /// Frees the models and drops any request and preparation.
    func unload() {
        condition.lock()
        defer { condition.unlock() }
        unloadLocked(reason: "requested")
    }

    private func releaseModelsUnderMemoryPressure() {
        condition.lock()
        defer { condition.unlock() }
        guard runtime != nil else { return }
        if let request, request.isDone == false {
            SpeakAUBenchmarkLog.write("memory pressure during a request; keeping the models")
            return
        }
        unloadLocked(reason: "memoryPressure")
    }

    private func unloadLocked(reason: String) {
        request?.task?.cancel()
        request = nil
        preparationTask?.cancel()
        preparationTask = nil
        preparation = nil
        preparedVoiceID = nil
        runtime = nil
        runtimeAssetRootURL = nil
        runtimeGeneration += 1
        condition.broadcast()
        SpeakAUBenchmarkLog.write("unloaded reason=\(reason)")
    }

    /// The runtime for the engine installed at `assetRootURL`, made again when the engine moved.
    private func runtimeLocked(assetRootURL: URL) -> KeyVoxPocketTTSRuntime {
        if let runtime, runtimeAssetRootURL == assetRootURL { return runtime }
        if runtime != nil {
            unloadLocked(reason: "assetRootChanged")
        }
        let runtime = KeyVoxPocketTTSRuntime(
            assetLayout: KeyVoxTTSAssetLayout(rootDirectoryURL: assetRootURL),
            linguisticAnalyzer: DictationLinguisticAnalyzer.make(
                portableResourceDirectory: { Self.containingAppBundleURL }
            ),
            loadsBackgroundSafeModels: false
        )
        self.runtime = runtime
        runtimeAssetRootURL = assetRootURL
        return runtime
    }

    private func finishPreparation(_ result: Preparation, generation: Int) {
        condition.lock()
        defer { condition.unlock() }
        guard generation == runtimeGeneration else { return }
        preparation = result
        preparationTask = nil
        condition.broadcast()
    }

    private func deliver(_ frame: KeyVoxTTSAudioFrame, to request: Request) {
        condition.lock()
        defer { condition.unlock() }
        request.frames.append(frame)
        condition.broadcast()
    }

    private func finish(_ request: Request, failure: SpeakAUContract.Failure?, failureMessage: String?) {
        condition.lock()
        defer { condition.unlock() }
        request.isDone = true
        request.failure = failure
        request.failureMessage = failureMessage
        condition.broadcast()
        SpeakAUBenchmarkLog.write("synthesize end failure=\(failure?.rawValue ?? "none") \(failureMessage ?? "") mem=\(SpeakAUBenchmarkLog.footprintMegabytes())")
    }

    /// The containing app's bundle, two levels above this extension's own.
    private static var containingAppBundleURL: URL {
        Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
    }
}
