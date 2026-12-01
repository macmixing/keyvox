import Foundation
import KeyVoxTTS

/// Synthesizes in the Speak AU extension, which keeps the GPU in the background, and streams
/// its frames back for the app's own playback. The extension loads only the GPU model set, so
/// compute-mode requests have nothing to switch.
final class SpeakAUPocketTTSRuntime: PocketTTSEngineRuntime {
    private typealias Key = SpeakAUContract.Key

    private let client: SpeakAUClient
    private let assetRootPath: String
    private let workQueue = DispatchQueue(label: "com.cueit.keyvox.speak-au-runtime", attributes: .concurrent)
    private var measuredSecondsPerFrame: Double?

    init(assetLayout: KeyVoxTTSAssetLayout, client: SpeakAUClient = SpeakAUClient()) {
        self.client = client
        assetRootPath = assetLayout.rootDirectoryURL.path
    }

    deinit {
        let client = client
        DispatchQueue.global(qos: .utility).async {
            client.disconnect()
        }
    }

    var synthesisProfile: TTSSynthesisProfile {
        TTSSynthesisProfile(
            keepsSpeedInBackground: true,
            measuredRealtimeFactor: measuredSecondsPerFrame.map {
                KeyVoxTTSWarmUpResult(secondsPerFrame: $0).realtimeFactor
            }
        )
    }

    func prepareIfNeeded() async throws {
        try await prepare(voice: nil)
    }

    func prepareVoiceIfNeeded(_ voice: KeyVoxTTSVoice) async throws {
        try await prepare(voice: voice)
    }

    func setPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) async {}

    func requestPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) {}

    func synthesizeStreaming(
        text: String,
        voice: KeyVoxTTSVoice,
        fastModeEnabled: Bool,
        startingChunkIndex: Int
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        let requestID = UUID().uuidString
        let client = client
        let assetRootPath = assetRootPath
        let reply = await perform {
            client.connect() ? client.send(.synthesize, [
                Key.assetRootPath: assetRootPath,
                Key.requestID: requestID,
                Key.text: text,
                Key.voice: voice.rawValue,
                Key.fastMode: fastModeEnabled,
                Key.startingChunkIndex: startingChunkIndex,
            ]) : nil
        }
        guard let reply else { throw SpeakAUError.unavailable }
        guard reply[Key.accepted] as? Bool == true else {
            throw SpeakAUError.failed(nil, message: nil)
        }
        return frameStream(requestID: requestID)
    }

    /// Without a voice the extension loads the models; with one it also loads the voice and
    /// warms everything up, measuring the device's synthesis speed.
    private func prepare(voice: KeyVoxTTSVoice?) async throws {
        let client = client
        let assetRootPath = assetRootPath
        let result: Result<Double?, SpeakAUError> = await perform {
            guard client.connect() else { return .failure(.unavailable) }
            var payload: [AnyHashable: Any] = [Key.assetRootPath: assetRootPath]
            if let voice {
                payload[Key.voice] = voice.rawValue
            }
            while true {
                guard let reply = client.send(.prepare, payload) else { return .failure(.unavailable) }
                switch (reply[Key.preparationState] as? String).flatMap(SpeakAUContract.PreparationState.init) {
                case .ready:
                    return .success(reply[Key.secondsPerFrame] as? Double)
                case .preparing:
                    continue
                case .failed, nil:
                    return .failure(.failed(
                        (reply[Key.failure] as? String).flatMap(SpeakAUContract.Failure.init),
                        message: reply[Key.failureMessage] as? String
                    ))
                }
            }
        }
        if let secondsPerFrame = try result.get() {
            measuredSecondsPerFrame = secondsPerFrame
        }
    }

    /// Long-polls the extension for the request's frames until it is done, failed, or the stream
    /// is cancelled, which cancels the request in the extension.
    private func frameStream(requestID: String) -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        let client = client
        let workQueue = workQueue
        return AsyncThrowingStream { continuation in
            let cancellation = SpeakAUStreamCancellation()
            continuation.onTermination = { termination in
                guard case .cancelled = termination else { return }
                cancellation.cancel()
                workQueue.async {
                    _ = client.send(.cancel, [Key.requestID: requestID])
                }
            }
            workQueue.async {
                while cancellation.isCancelled == false {
                    guard let reply = client.send(.poll, [Key.requestID: requestID]) else {
                        continuation.finish(throwing: SpeakAUError.unavailable)
                        return
                    }
                    for encodedFrame in reply[Key.frames] as? [[String: Any]] ?? [] {
                        guard let frame = SpeakAUFrameCoding.decode(encodedFrame) else { continue }
                        continuation.yield(frame)
                    }
                    guard reply[Key.isDone] as? Bool == true else { continue }
                    if let rawFailure = reply[Key.failure] as? String {
                        continuation.finish(throwing: SpeakAUError.failed(
                            SpeakAUContract.Failure(rawValue: rawFailure),
                            message: reply[Key.failureMessage] as? String
                        ))
                    } else {
                        continuation.finish()
                    }
                    return
                }
            }
        }
    }

    private func perform<Result: Sendable>(_ work: @escaping @Sendable () -> Result) async -> Result {
        await withCheckedContinuation { continuation in
            workQueue.async {
                continuation.resume(returning: work())
            }
        }
    }
}
