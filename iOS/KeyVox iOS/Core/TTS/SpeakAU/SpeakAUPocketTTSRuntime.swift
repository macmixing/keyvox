import Foundation
import KeyVoxTTS

/// Synthesizes in the Speak AU extension, which keeps its speed in the background, and streams
/// its frames back for the app's own playback. The extension runs the same models in every
/// compute mode, so compute-mode requests have nothing to switch. A request that cannot go on fails instead of
/// losing speed, so its fallback is the one to report a loss.
final class SpeakAUPocketTTSRuntime: PocketTTSEngineRuntime {
    private typealias Key = SpeakAUContract.Key

    private let client: any SpeakAUConnection
    private let assetRootPath: String
    private let workQueue = DispatchQueue(label: "com.cueit.keyvox.speak-au-runtime", attributes: .concurrent)

    init(assetLayout: KeyVoxTTSAssetLayout, client: any SpeakAUConnection = SpeakAUClient()) {
        self.client = client
        assetRootPath = assetLayout.rootDirectoryURL.path
    }

    deinit {
        let client = client
        DispatchQueue.global(qos: .utility).async {
            client.disconnect()
        }
    }

    var synthesisKeepsSpeedInBackground: Bool { true }

    func prepareIfNeeded() async throws {
        try await prepare(voice: nil)
    }

    func prepareVoiceIfNeeded(_ voice: KeyVoxTTSVoice) async throws {
        try await prepare(voice: voice)
    }

    func prewarmOutsideApp(_ voice: KeyVoxTTSVoice) async -> Bool {
        do {
            try await prepare(voice: voice)
            return true
        } catch {
            return false
        }
    }

    func setPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) async {}

    func requestPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) {}

    func synthesizeStreaming(
        text: String,
        voice: KeyVoxTTSVoice,
        startingChunkIndex: Int,
        onBackgroundSpeedLost: @escaping @MainActor () -> KeyVoxTTSComputeMode
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        let requestID = UUID().uuidString
        let client = client
        let assetRootPath = assetRootPath
        let accepted: Bool? = await perform {
            client.sendStartingExtensionIfNeeded(.synthesize, [
                Key.assetRootPath: assetRootPath,
                Key.requestID: requestID,
                Key.text: text,
                Key.voice: voice.rawValue,
                Key.startingChunkIndex: startingChunkIndex,
            ]).map { $0[Key.accepted] as? Bool == true }
        }
        guard let accepted else { throw SpeakAUError.unavailable }
        guard accepted else {
            throw SpeakAUError.failed(nil, message: nil)
        }
        return frameStream(requestID: requestID)
    }

    /// Without a voice the extension loads the models; with one it also loads the voice and
    /// warms everything up.
    private func prepare(voice: KeyVoxTTSVoice?) async throws {
        let client = client
        let assetRootPath = assetRootPath
        let result: Result<Void, SpeakAUError> = await perform {
            var payload: [AnyHashable: Any] = [Key.assetRootPath: assetRootPath]
            if let voice {
                payload[Key.voice] = voice.rawValue
            }
            var reply = client.sendStartingExtensionIfNeeded(.prepare, payload)
            // A process that goes away while it is still preparing is started once more.
            var hasStartedExtensionWhilePreparing = false
            while true {
                guard let currentReply = reply else { return .failure(.unavailable) }
                switch (currentReply[Key.preparationState] as? String).flatMap(SpeakAUContract.PreparationState.init) {
                case .ready:
                    return .success(())
                case .preparing:
                    reply = client.send(.prepare, payload)
                    if reply == nil, hasStartedExtensionWhilePreparing == false {
                        hasStartedExtensionWhilePreparing = true
                        reply = client.sendStartingExtensionIfNeeded(.prepare, payload)
                    }
                case .failed, nil:
                    return .failure(.failed(
                        (currentReply[Key.failure] as? String).flatMap(SpeakAUContract.Failure.init),
                        message: currentReply[Key.failureMessage] as? String
                    ))
                }
            }
        }
        try result.get()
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
