import Foundation
import KeyVoxTTS

/// Synthesizes in the Speak AU extension and falls back to the app's own runtime when the
/// extension cannot start, fails, or its process goes away. A request cut off partway resumes
/// in the app's runtime from the start of the chunk that was cut off, so no chunk is skipped.
/// Once fallen back, this runtime stays on the app's runtime; the engine makes a new one, which
/// tries the extension again, after it unloads.
final class FallbackPocketTTSEngineRuntime: PocketTTSEngineRuntime {
    private let primary: any PocketTTSEngineRuntime
    private let makeFallback: () -> any PocketTTSEngineRuntime
    private var fallback: (any PocketTTSEngineRuntime)?
    private var isUsingFallback = false
    private var preferredComputeMode: KeyVoxTTSComputeMode = .foreground

    init(
        primary: any PocketTTSEngineRuntime,
        makeFallback: @escaping () -> any PocketTTSEngineRuntime
    ) {
        self.primary = primary
        self.makeFallback = makeFallback
    }

    var synthesisKeepsSpeedInBackground: Bool {
        isUsingFallback ? (fallback?.synthesisKeepsSpeedInBackground ?? false) : primary.synthesisKeepsSpeedInBackground
    }

    func prepareIfNeeded() async throws {
        if isUsingFallback == false {
            do {
                try await primary.prepareIfNeeded()
                return
            } catch {
                switchToFallback(after: error, context: "prepare")
            }
        }
        try await fallbackRuntime().prepareIfNeeded()
    }

    func prepareVoiceIfNeeded(_ voice: KeyVoxTTSVoice) async throws {
        if isUsingFallback == false {
            do {
                try await primary.prepareVoiceIfNeeded(voice)
                return
            } catch {
                switchToFallback(after: error, context: "prepareVoice")
            }
        }
        try await fallbackRuntime().prepareVoiceIfNeeded(voice)
    }

    func setPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) async {
        preferredComputeMode = mode
        await fallback?.setPreferredComputeMode(mode)
    }

    func requestPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) {
        preferredComputeMode = mode
        fallback?.requestPreferredComputeMode(mode)
    }

    func synthesizeStreaming(
        text: String,
        voice: KeyVoxTTSVoice,
        fastModeEnabled: Bool,
        startingChunkIndex: Int
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        if isUsingFallback == false {
            do {
                let primaryStream = try await primary.synthesizeStreaming(
                    text: text,
                    voice: voice,
                    fastModeEnabled: fastModeEnabled,
                    startingChunkIndex: startingChunkIndex
                )
                return resumingStream(
                    primaryStream,
                    text: text,
                    voice: voice,
                    fastModeEnabled: fastModeEnabled,
                    startingChunkIndex: startingChunkIndex
                )
            } catch {
                switchToFallback(after: error, context: "synthesize")
            }
        }
        return try await fallbackStream(
            text: text,
            voice: voice,
            fastModeEnabled: fastModeEnabled,
            startingChunkIndex: startingChunkIndex
        )
    }

    /// Passes the primary stream's frames on, and if it fails, finishes the request from the
    /// first chunk it had not finished.
    private func resumingStream(
        _ primaryStream: AsyncThrowingStream<KeyVoxTTSAudioFrame, Error>,
        text: String,
        voice: KeyVoxTTSVoice,
        fastModeEnabled: Bool,
        startingChunkIndex: Int
    ) -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { [weak self] in
                var resumeChunkIndex = startingChunkIndex
                do {
                    for try await frame in primaryStream {
                        if frame.isChunkFinalBatch {
                            resumeChunkIndex = frame.chunkIndex + 1
                        }
                        continuation.yield(frame)
                    }
                    continuation.finish()
                    return
                } catch {
                    guard Task.isCancelled == false, let self else {
                        continuation.finish()
                        return
                    }
                    self.switchToFallback(after: error, context: "stream at chunk \(resumeChunkIndex)")
                }

                do {
                    guard let self else { return continuation.finish() }
                    let fallbackStream = try await self.fallbackStream(
                        text: text,
                        voice: voice,
                        fastModeEnabled: fastModeEnabled,
                        startingChunkIndex: resumeChunkIndex
                    )
                    for try await frame in fallbackStream {
                        continuation.yield(frame)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private func fallbackStream(
        text: String,
        voice: KeyVoxTTSVoice,
        fastModeEnabled: Bool,
        startingChunkIndex: Int
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        let fallback = fallbackRuntime()
        try await fallback.prepareIfNeeded()
        return try await fallback.synthesizeStreaming(
            text: text,
            voice: voice,
            fastModeEnabled: fastModeEnabled,
            startingChunkIndex: startingChunkIndex
        )
    }

    private func switchToFallback(after error: Error, context: String) {
        guard isUsingFallback == false else { return }
        isUsingFallback = true
        Self.log("Falling back to the in-process runtime during \(context): \(error)")
    }

    private func fallbackRuntime() -> any PocketTTSEngineRuntime {
        if let fallback { return fallback }
        let fallback = makeFallback()
        fallback.requestPreferredComputeMode(preferredComputeMode)
        self.fallback = fallback
        return fallback
    }

    private static func log(_ message: String) {
        #if DEBUG
        NSLog("[FallbackPocketTTSEngineRuntime] %@", message)
        #endif
        SpeakBenchmarkLog.write("fallback: \(message)")
    }
}
