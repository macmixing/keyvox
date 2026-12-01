import Foundation
import KeyVoxTTS
import Testing
@testable import KeyVox_iOS

@MainActor
struct FallbackPocketTTSEngineRuntimeTests {
    @Test func usesThePrimaryWhenItPrepares() async throws {
        let primary = ScriptedRuntime(profile: backgroundCapable)
        let fallback = ScriptedRuntime(profile: .inProcess)
        var fallbackCreationCount = 0
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) {
            fallbackCreationCount += 1
            return fallback
        }

        try await runtime.prepareIfNeeded()

        #expect(primary.prepareCount == 1)
        #expect(fallbackCreationCount == 0)
        #expect(runtime.synthesisProfile == backgroundCapable)
    }

    @Test func fallsBackWhenThePrimaryCannotPrepare() async throws {
        let primary = ScriptedRuntime(profile: backgroundCapable)
        primary.failsToPrepare = true
        let fallback = ScriptedRuntime(profile: .inProcess)
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) { fallback }

        try await runtime.prepareIfNeeded()
        try await runtime.prepareIfNeeded()

        #expect(primary.prepareCount == 1)
        #expect(fallback.prepareCount == 2)
        #expect(runtime.synthesisProfile == .inProcess)
    }

    @Test func passesTheComputeModeOnToALaterFallback() async throws {
        let primary = ScriptedRuntime(profile: backgroundCapable)
        primary.failsToPrepare = true
        let fallback = ScriptedRuntime(profile: .inProcess)
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) { fallback }

        runtime.requestPreferredComputeMode(.backgroundSafe)
        try await runtime.prepareIfNeeded()

        #expect(fallback.requestedModes == [.backgroundSafe])
    }

    @Test func resumesACutOffRequestFromTheChunkItHadNotFinished() async throws {
        let primary = ScriptedRuntime(profile: backgroundCapable)
        primary.streamFrames = [frame(chunk: 0, isFinal: true), frame(chunk: 1, isFinal: false)]
        primary.streamFailsAfterFrames = true
        let fallback = ScriptedRuntime(profile: .inProcess)
        fallback.streamFrames = [frame(chunk: 1, isFinal: true), frame(chunk: 2, isFinal: true)]
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) { fallback }

        let stream = try await runtime.synthesizeStreaming(
            text: "text",
            voice: .alba,
            fastModeEnabled: true,
            startingChunkIndex: 0
        )
        var received: [Int] = []
        for try await frame in stream {
            received.append(frame.chunkIndex)
        }

        #expect(received == [0, 1, 1, 2])
        #expect(fallback.startingChunkIndices == [1])
        #expect(fallback.prepareCount == 1)
        #expect(runtime.synthesisProfile == .inProcess)
    }

    @Test func fallsBackWhenThePrimaryCannotStartARequest() async throws {
        let primary = ScriptedRuntime(profile: backgroundCapable)
        primary.failsToStartStream = true
        let fallback = ScriptedRuntime(profile: .inProcess)
        fallback.streamFrames = [frame(chunk: 0, isFinal: true)]
        let runtime = FallbackPocketTTSEngineRuntime(primary: primary) { fallback }

        let stream = try await runtime.synthesizeStreaming(
            text: "text",
            voice: .alba,
            fastModeEnabled: false,
            startingChunkIndex: 0
        )
        var received: [Int] = []
        for try await frame in stream {
            received.append(frame.chunkIndex)
        }

        #expect(received == [0])
        #expect(fallback.startingChunkIndices == [0])
    }

    private let backgroundCapable = TTSSynthesisProfile(keepsSpeedInBackground: true, measuredRealtimeFactor: 3)

    private func frame(chunk: Int, isFinal: Bool) -> KeyVoxTTSAudioFrame {
        KeyVoxTTSAudioFrame(
            samples: [0],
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
    let synthesisProfile: TTSSynthesisProfile
    var failsToPrepare = false
    var failsToStartStream = false
    var streamFrames: [KeyVoxTTSAudioFrame] = []
    var streamFailsAfterFrames = false
    private(set) var prepareCount = 0
    private(set) var requestedModes: [KeyVoxTTSComputeMode] = []
    private(set) var startingChunkIndices: [Int] = []

    init(profile: TTSSynthesisProfile) {
        synthesisProfile = profile
    }

    func prepareIfNeeded() async throws {
        prepareCount += 1
        if failsToPrepare { throw ScriptedFailure() }
    }

    func prepareVoiceIfNeeded(_ voice: KeyVoxTTSVoice) async throws {
        if failsToPrepare { throw ScriptedFailure() }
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
        startingChunkIndex: Int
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
