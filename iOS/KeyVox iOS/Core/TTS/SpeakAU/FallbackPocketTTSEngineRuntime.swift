import Foundation
import KeyVoxTTS

/// Synthesizes in the Speak AU extension and falls back to the app's own runtime when the
/// extension cannot start, fails, or its process goes away. A request cut off partway resumes
/// in the app's runtime from the start of the chunk that was cut off, leaving out as much of that
/// chunk's audio as already went out, so nothing is skipped or heard twice. Once fallen back,
/// this runtime stays on the app's runtime; the engine makes a new one, which tries the extension
/// again, after it unloads.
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

    /// Only the extension is prewarmed; one that cannot prepare leaves nothing loaded in the app.
    func prewarmOutsideApp(_ voice: KeyVoxTTSVoice) async -> Bool {
        guard isUsingFallback == false else { return false }
        return await primary.prewarmOutsideApp(voice)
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
        startingChunkIndex: Int,
        onBackgroundSpeedLost: @escaping @MainActor () -> KeyVoxTTSComputeMode
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        if isUsingFallback == false {
            do {
                let primaryStream = try await primary.synthesizeStreaming(
                    text: text,
                    voice: voice,
                    fastModeEnabled: fastModeEnabled,
                    startingChunkIndex: startingChunkIndex,
                    onBackgroundSpeedLost: onBackgroundSpeedLost
                )
                return resumingStream(
                    primaryStream,
                    text: text,
                    voice: voice,
                    fastModeEnabled: fastModeEnabled,
                    startingChunkIndex: startingChunkIndex,
                    onBackgroundSpeedLost: onBackgroundSpeedLost
                )
            } catch {
                switchToFallback(after: error, context: "synthesize")
            }
        }
        return try await fallbackStream(
            text: text,
            voice: voice,
            fastModeEnabled: fastModeEnabled,
            startingChunkIndex: startingChunkIndex,
            onBackgroundSpeedLost: onBackgroundSpeedLost
        )
    }

    /// Passes the primary stream's frames on, and if it fails, finishes the request from the
    /// first chunk it had not finished. The request holds this runtime until it ends, so the
    /// engine letting go of the runtime partway does not end the request early.
    private func resumingStream(
        _ primaryStream: AsyncThrowingStream<KeyVoxTTSAudioFrame, Error>,
        text: String,
        voice: KeyVoxTTSVoice,
        fastModeEnabled: Bool,
        startingChunkIndex: Int,
        onBackgroundSpeedLost: @escaping @MainActor () -> KeyVoxTTSComputeMode
    ) -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { [self] in
                var resumeChunkIndex = startingChunkIndex
                var deliveredSampleCountOfResumeChunk = 0
                var chunkCount: Int?
                do {
                    for try await frame in primaryStream {
                        chunkCount = frame.chunkCount
                        if frame.isChunkFinalBatch {
                            resumeChunkIndex = frame.chunkIndex + 1
                            deliveredSampleCountOfResumeChunk = 0
                        } else {
                            deliveredSampleCountOfResumeChunk += frame.sampleCount
                        }
                        continuation.yield(frame)
                    }
                    continuation.finish()
                    return
                } catch {
                    guard Task.isCancelled == false else {
                        continuation.finish()
                        return
                    }
                    if let chunkCount, resumeChunkIndex >= chunkCount {
                        // Every chunk went out before the cut, so nothing is left to resume.
                        continuation.finish()
                        return
                    }
                    switchToFallback(after: error, context: "stream at chunk \(resumeChunkIndex)")
                }

                do {
                    if primary.synthesisKeepsSpeedInBackground {
                        preferredComputeMode = onBackgroundSpeedLost()
                    }
                    let fallbackStream = try await fallbackStream(
                        text: text,
                        voice: voice,
                        fastModeEnabled: fastModeEnabled,
                        startingChunkIndex: resumeChunkIndex,
                        onBackgroundSpeedLost: onBackgroundSpeedLost
                    )
                    var sampleCountToLeaveOut = deliveredSampleCountOfResumeChunk
                    for try await frame in fallbackStream {
                        guard sampleCountToLeaveOut > 0, frame.chunkIndex == resumeChunkIndex else {
                            continuation.yield(frame)
                            continue
                        }
                        let leftOutSampleCount = min(sampleCountToLeaveOut, frame.sampleCount)
                        sampleCountToLeaveOut -= leftOutSampleCount
                        if leftOutSampleCount == frame.sampleCount, frame.isChunkFinalBatch == false {
                            continue
                        }
                        continuation.yield(Self.frame(frame, leavingOutFirst: leftOutSampleCount))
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
        startingChunkIndex: Int,
        onBackgroundSpeedLost: @escaping @MainActor () -> KeyVoxTTSComputeMode
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        let fallback = fallbackRuntime()
        try await fallback.prepareIfNeeded()
        return try await fallback.synthesizeStreaming(
            text: text,
            voice: voice,
            fastModeEnabled: fastModeEnabled,
            startingChunkIndex: startingChunkIndex,
            onBackgroundSpeedLost: onBackgroundSpeedLost
        )
    }

    /// `frame` without its first `sampleCount` samples; a chunk's last batch stays, even empty,
    /// so the chunk still ends.
    private static func frame(_ frame: KeyVoxTTSAudioFrame, leavingOutFirst sampleCount: Int) -> KeyVoxTTSAudioFrame {
        KeyVoxTTSAudioFrame(
            samples: Array(frame.samples.dropFirst(sampleCount)),
            frameIndex: frame.frameIndex,
            chunkIndex: frame.chunkIndex,
            chunkCount: frame.chunkCount,
            computeMode: frame.computeMode,
            isChunkFinalBatch: frame.isChunkFinalBatch,
            chunkDebugID: frame.chunkDebugID,
            estimatedRemainingSampleCount: frame.estimatedRemainingSampleCount,
            chunkGeneratedSampleCount: frame.chunkGeneratedSampleCount,
            chunkGenerationDurationSeconds: frame.chunkGenerationDurationSeconds,
            chunkCompute: frame.chunkCompute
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
    }
}
