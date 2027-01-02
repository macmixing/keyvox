import Foundation
import XCTest
import KeyVoxParakeet

final class ParakeetBackendIntegrationTests: XCTestCase {
    func testExternalBackendReceivesAudioAndUnload() async throws {
        let model = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: model)
        defer { try? FileManager.default.removeItem(at: model) }
        let backend = RecordingBackend()
        let parakeet = try Parakeet(fromModelURL: model, backendFactory: { url in
            XCTAssertEqual(url, model)
            return backend
        })
        let frames: [Float] = [0.25, -0.25]
        let result = try await parakeet.transcribeWithMetadata(audioFrames: frames)
        XCTAssertEqual(backend.frames, frames)
        XCTAssertEqual(result, backend.result)
        parakeet.unload()
        XCTAssertTrue(backend.didUnload)
        do {
            _ = try await parakeet.transcribe(audioFrames: frames)
            XCTFail("Expected unavailable runtime after unload")
        } catch {
            XCTAssertEqual(error as? ParakeetError, .runtimeUnavailable)
        }
    }

    func testWordingsReachTheBackendUntilItIsUnloaded() async throws {
        let model = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: model)
        defer { try? FileManager.default.removeItem(at: model) }
        let recording = ParakeetRecording(text: "text")
        let wording = ParakeetWording(range: 0..<4, text: "other") { _ in -10 }
        let backends: [(any ParakeetRuntimeBackend, ParakeetWordingFit?)] = [
            (RecordingBackend(), nil),
            (ComparingBackend(), ParakeetWordingFit(difference: -2, heardLogProbability: -0.5, tokenCount: 1)),
        ]
        for (backend, fit) in backends {
            let parakeet = try Parakeet(fromModelURL: model, backendFactory: { _ in backend })
            let fits = await parakeet.fits(of: [wording], in: recording)
            XCTAssertEqual(fits, [fit])
            parakeet.unload()
            let fitsAfterUnload = await parakeet.fits(of: [wording], in: recording)
            XCTAssertEqual(fitsAfterUnload, [nil])
        }
    }

    #if !canImport(CoreML)
    func testDefaultBackendReportsUnavailableForModelDirectory() throws {
        let model = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: model, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: model) }
        XCTAssertThrowsError(try Parakeet(fromModelURL: model)) {
            XCTAssertEqual($0 as? ParakeetError, .runtimeUnavailable)
        }
    }
    #endif
}

private final class RecordingBackend: ParakeetRuntimeBackend {
    var frames: [Float] = []
    var didUnload = false
    let result = ParakeetTranscriptionResult(segments: [])

    func transcribe(audioFrames: [Float], params: ParakeetParams) async throws -> ParakeetTranscriptionResult {
        frames = audioFrames
        return result
    }

    func cancelCurrentTranscription() {}
    func unload() { didUnload = true }
}

private final class ComparingBackend: ParakeetRuntimeBackend {
    func transcribe(audioFrames: [Float], params: ParakeetParams) async throws -> ParakeetTranscriptionResult {
        ParakeetTranscriptionResult(segments: [])
    }

    func fits(
        of wordings: [ParakeetWording],
        in recording: ParakeetRecording,
        maximumStepCount: Int
    ) async -> [ParakeetWordingFit?] {
        wordings.map { _ in ParakeetWordingFit(difference: -2, heardLogProbability: -0.5, tokenCount: 1) }
    }

    func cancelCurrentTranscription() {}
    func unload() {}
}
