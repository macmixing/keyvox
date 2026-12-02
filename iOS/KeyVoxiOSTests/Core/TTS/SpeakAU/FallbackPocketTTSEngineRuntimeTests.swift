import Foundation
import KeyVoxTTS
import Testing
@testable import KeyVox_iOS

@MainActor
struct FallbackPocketTTSEngineRuntimeTests {
    @Test func usesThePrimaryWhenItPrepares() async throws {
        let primary = ScriptedRuntime(keepsSpeedInBackground: true)
        let fallback = ScriptedRuntime(keepsSpeedInBackground: false)
        var fallbackCreationCount = 0
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) {
            fallbackCreationCount += 1
            return fallback
        }

        try await runtime.prepareIfNeeded()

        #expect(primary.prepareCount == 1)
        #expect(fallbackCreationCount == 0)
        #expect(runtime.synthesisKeepsSpeedInBackground)
    }

    @Test func fallsBackWhenThePrimaryCannotPrepare() async throws {
        let primary = ScriptedRuntime(keepsSpeedInBackground: true)
        primary.failsToPrepare = true
        let fallback = ScriptedRuntime(keepsSpeedInBackground: false)
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) { fallback }

        try await runtime.prepareIfNeeded()
        try await runtime.prepareIfNeeded()

        #expect(primary.prepareCount == 1)
        #expect(fallback.prepareCount == 2)
        #expect(runtime.synthesisKeepsSpeedInBackground == false)
    }

    @Test func passesTheComputeModeOnToALaterFallback() async throws {
        let primary = ScriptedRuntime(keepsSpeedInBackground: true)
        primary.failsToPrepare = true
        let fallback = ScriptedRuntime(keepsSpeedInBackground: false)
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) { fallback }

        runtime.requestPreferredComputeMode(.backgroundSafe)
        try await runtime.prepareIfNeeded()

        #expect(fallback.requestedModes == [.backgroundSafe])
    }

    @Test func resumesACutOffRequestFromTheChunkItHadNotFinished() async throws {
        let primary = ScriptedRuntime(keepsSpeedInBackground: true)
        primary.streamFrames = [frame(chunk: 0, isFinal: true), frame(chunk: 1, isFinal: false)]
        primary.streamFailsAfterFrames = true
        let fallback = ScriptedRuntime(keepsSpeedInBackground: false)
        fallback.streamFrames = [frame(chunk: 1, isFinal: true), frame(chunk: 2, isFinal: true)]
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) { fallback }

        let stream = try await runtime.synthesizeStreaming(
            text: "text",
            voice: .alba,
            fastModeEnabled: true,
            startingChunkIndex: 0,
            onBackgroundSpeedLost: { .foreground }
        )
        var received: [Int] = []
        for try await frame in stream {
            received.append(frame.chunkIndex)
        }

        #expect(received == [0, 1, 1, 2])
        #expect(fallback.startingChunkIndices == [1])
        #expect(fallback.prepareCount == 1)
        #expect(runtime.synthesisKeepsSpeedInBackground == false)
    }

    @Test func fallsBackWhenThePrimaryCannotStartARequest() async throws {
        let primary = ScriptedRuntime(keepsSpeedInBackground: true)
        primary.failsToStartStream = true
        let fallback = ScriptedRuntime(keepsSpeedInBackground: false)
        fallback.streamFrames = [frame(chunk: 0, isFinal: true)]
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) { fallback }
        var lossReportCount = 0

        let stream = try await runtime.synthesizeStreaming(
            text: "text",
            voice: .alba,
            fastModeEnabled: false,
            startingChunkIndex: 0,
            onBackgroundSpeedLost: {
                lossReportCount += 1
                return .foreground
            }
        )
        var received: [Int] = []
        for try await frame in stream {
            received.append(frame.chunkIndex)
        }

        #expect(received == [0])
        #expect(fallback.startingChunkIndices == [0])
        #expect(lossReportCount == 0)
    }

    @Test func aResumedRequestLeavesOutTheCutChunkAudioThatAlreadyWentOut() async throws {
        let primary = ScriptedRuntime(keepsSpeedInBackground: true)
        primary.streamFrames = [
            frame(chunk: 0, isFinal: true, samples: [0, 0]),
            frame(chunk: 1, isFinal: false, samples: [1, 2, 3]),
        ]
        primary.streamFailsAfterFrames = true
        let fallback = ScriptedRuntime(keepsSpeedInBackground: false)
        fallback.streamFrames = [
            frame(chunk: 1, isFinal: false, samples: [9, 9]),
            frame(chunk: 1, isFinal: false, samples: [9, 7]),
            frame(chunk: 1, isFinal: true, samples: [6]),
            frame(chunk: 2, isFinal: true, samples: [5]),
        ]
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) { fallback }

        let received = try await samples(of: runtime)

        #expect(received == [[0, 0], [1, 2, 3], [7], [6], [5]])
    }

    @Test func aCutChunkWhoseAudioAllWentOutStillEnds() async throws {
        let primary = ScriptedRuntime(keepsSpeedInBackground: true)
        primary.streamFrames = [frame(chunk: 0, isFinal: false, samples: [1, 2])]
        primary.streamFailsAfterFrames = true
        let fallback = ScriptedRuntime(keepsSpeedInBackground: false)
        fallback.streamFrames = [
            frame(chunk: 0, isFinal: false, samples: [9]),
            frame(chunk: 0, isFinal: true, samples: [9]),
        ]
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) { fallback }

        let stream = try await runtime.synthesizeStreaming(
            text: "text",
            voice: .alba,
            fastModeEnabled: true,
            startingChunkIndex: 0,
            onBackgroundSpeedLost: { .foreground }
        )
        var received: [(samples: [Float], isFinal: Bool)] = []
        for try await frame in stream {
            received.append((frame.samples, frame.isChunkFinalBatch))
        }

        #expect(received.map(\.samples) == [[1, 2], []])
        #expect(received.last?.isFinal == true)
    }

    @Test func aCutAfterTheLastChunkEndsTheRequestWithoutTheFallback() async throws {
        let primary = ScriptedRuntime(keepsSpeedInBackground: true)
        primary.streamFrames = [frame(chunk: 0, isFinal: true), frame(chunk: 1, isFinal: true), frame(chunk: 2, isFinal: true)]
        primary.streamFailsAfterFrames = true
        var fallbackCreationCount = 0
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) {
            fallbackCreationCount += 1
            return ScriptedRuntime(keepsSpeedInBackground: false)
        }

        let received = try await samples(of: runtime)

        #expect(received.count == 3)
        #expect(fallbackCreationCount == 0)
        #expect(runtime.synthesisKeepsSpeedInBackground)
    }

    @Test func aCutReportsTheSpeedLossOnceAndRunsTheRestInTheModeItReturns() async throws {
        let primary = ScriptedRuntime(keepsSpeedInBackground: true)
        primary.streamFrames = [frame(chunk: 0, isFinal: true)]
        primary.streamFailsAfterFrames = true
        let fallback = ScriptedRuntime(keepsSpeedInBackground: false)
        fallback.streamFrames = [frame(chunk: 1, isFinal: true), frame(chunk: 2, isFinal: true)]
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) { fallback }
        var lossReportCount = 0

        let stream = try await runtime.synthesizeStreaming(
            text: "text",
            voice: .alba,
            fastModeEnabled: true,
            startingChunkIndex: 0,
            onBackgroundSpeedLost: {
                lossReportCount += 1
                return .backgroundSafe
            }
        )
        for try await _ in stream {}

        #expect(lossReportCount == 1)
        #expect(fallback.requestedModes == [.backgroundSafe])
    }

    @Test func aRequestOutlivesTheEngineLettingGoOfItsRuntime() async throws {
        let primary = ScriptedRuntime(keepsSpeedInBackground: true)
        primary.streamFrames = [frame(chunk: 0, isFinal: true)]
        primary.streamFailsAfterFrames = true
        let fallback = ScriptedRuntime(keepsSpeedInBackground: false)
        fallback.streamFrames = [frame(chunk: 1, isFinal: true), frame(chunk: 2, isFinal: true)]
        var runtime: FallbackPocketTTSEngineRuntime? = FallbackPocketTTSEngineRuntime(primary: primary) { fallback }

        let stream = try await runtime?.synthesizeStreaming(
            text: "text",
            voice: .alba,
            fastModeEnabled: true,
            startingChunkIndex: 0,
            onBackgroundSpeedLost: { .foreground }
        )
        runtime = nil
        var received: [Int] = []
        for try await frame in try #require(stream) {
            received.append(frame.chunkIndex)
        }

        #expect(received == [0, 1, 2])
    }

    @Test func prewarmsOnlyThePrimary() async {
        let primary = ScriptedRuntime(keepsSpeedInBackground: true)
        primary.failsToPrepare = true
        var fallbackCreationCount = 0
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) {
            fallbackCreationCount += 1
            return ScriptedRuntime(keepsSpeedInBackground: false)
        }

        let isPrewarmed = await runtime.prewarmOutsideApp(.alba)

        #expect(isPrewarmed == false)
        #expect(fallbackCreationCount == 0)
    }

    private func samples(of runtime: FallbackPocketTTSEngineRuntime) async throws -> [[Float]] {
        let stream = try await runtime.synthesizeStreaming(
            text: "text",
            voice: .alba,
            fastModeEnabled: true,
            startingChunkIndex: 0,
            onBackgroundSpeedLost: { .foreground }
        )
        var received: [[Float]] = []
        for try await frame in stream {
            received.append(frame.samples)
        }
        return received
    }

    private func frame(chunk: Int, isFinal: Bool, samples: [Float] = [0]) -> KeyVoxTTSAudioFrame {
        KeyVoxTTSAudioFrame(
            samples: samples,
            frameIndex: 0,
            chunkIndex: chunk,
            chunkCount: 3,
            computeMode: .foreground,
            isChunkFinalBatch: isFinal,
            chunkDebugID: "chunk\(chunk)",
            estimatedRemainingSampleCount: 0
        )
    }
}

private struct ScriptedFailure: Error {}

@MainActor
private final class ScriptedRuntime: PocketTTSEngineRuntime {
    let synthesisKeepsSpeedInBackground: Bool
    var failsToPrepare = false
    var failsToStartStream = false
    var streamFrames: [KeyVoxTTSAudioFrame] = []
    var streamFailsAfterFrames = false
    private(set) var prepareCount = 0
    private(set) var requestedModes: [KeyVoxTTSComputeMode] = []
    private(set) var startingChunkIndices: [Int] = []

    init(keepsSpeedInBackground: Bool) {
        synthesisKeepsSpeedInBackground = keepsSpeedInBackground
    }

    func prepareIfNeeded() async throws {
        prepareCount += 1
        if failsToPrepare { throw ScriptedFailure() }
    }

    func prepareVoiceIfNeeded(_ voice: KeyVoxTTSVoice) async throws {
        if failsToPrepare { throw ScriptedFailure() }
    }

    func prewarmOutsideApp(_ voice: KeyVoxTTSVoice) async -> Bool {
        failsToPrepare == false
    }

    func setPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) async {
        requestedModes.append(mode)
    }

    func requestPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) {
        requestedModes.append(mode)
    }

    func synthesizeStreaming(
        text: String,
        voice: KeyVoxTTSVoice,
        fastModeEnabled: Bool,
        startingChunkIndex: Int,
        onBackgroundSpeedLost: @escaping @MainActor () -> KeyVoxTTSComputeMode
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        if failsToStartStream { throw ScriptedFailure() }
        startingChunkIndices.append(startingChunkIndex)
        let frames = streamFrames
        let failsAfterFrames = streamFailsAfterFrames
        return AsyncThrowingStream { continuation in
            for frame in frames {
                continuation.yield(frame)
            }
            if failsAfterFrames {
                continuation.finish(throwing: ScriptedFailure())
            } else {
                continuation.finish()
            }
        }
    }
}
