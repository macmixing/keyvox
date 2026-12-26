import XCTest
import KeyVoxWhisper
@testable import KeyVoxCore

@MainActor
final class WhisperServiceWarmupTests: LinguisticAnalyzerTestCase {
    func testWarmupLoadsVoiceActivityDetectorOffMainThread() async {
        let detectorLoaded = expectation(description: "voice activity detector factory invoked")
        let service = WhisperService(
            voiceActivityDetectorFactory: {
                XCTAssertFalse(Thread.isMainThread)
                detectorLoaded.fulfill()
                return nil
            }
        )

        service.warmup()

        await fulfillment(of: [detectorLoaded], timeout: 1.0)
    }

    func testPreloadReturnsAfterInFlightLoadCompletes() async {
        let detectorLoaded = expectation(description: "voice activity detector factory invoked once")
        let service = WhisperService(
            voiceActivityDetectorFactory: {
                detectorLoaded.fulfill()
                return nil
            }
        )

        service.warmup()
        await service.preloadIfNeeded()

        await fulfillment(of: [detectorLoaded], timeout: 0)
    }

    func testTranscribeDuringWarmupReusesInFlightLoad() async throws {
        let modelURL = try makeModelFile()
        let unloadableModelURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("keyvox-core-whisper-missing-\(UUID().uuidString).bin")
        let detectorLoaded = expectation(description: "voice activity detector factory invoked once")
        let modelLoaded = expectation(description: "whisper factory invoked once")
        let service = WhisperService(
            modelPathResolver: { modelURL.path },
            voiceActivityDetectorFactory: {
                detectorLoaded.fulfill()
                return nil
            },
            whisperFactory: { _, params in
                modelLoaded.fulfill()
                return Whisper(fromFileURL: unloadableModelURL, withParams: params)
            }
        )

        service.warmup()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            service.transcribe(audioFrames: Array(repeating: 0, count: 16_000)) { _ in
                continuation.resume()
            }
        }

        await fulfillment(of: [detectorLoaded, modelLoaded], timeout: 1.0)
    }

    func testDictationThatEndsDuringTheReloadSkipsTheSilentRun() async throws {
        let modelURL = try makeModelFile()
        let modelLoaded = expectation(description: "whisper factory invoked for the first load and one reload")
        modelLoaded.expectedFulfillmentCount = 2
        let service = WhisperService(
            modelPathResolver: { modelURL.path },
            voiceActivityDetectorFactory: { nil },
            whisperFactory: { _, params in
                modelLoaded.fulfill()
                return Self.whisperWithoutModel(params)
            }
        )
        await service.preloadIfNeeded()
        service.unloadModel()
        XCTAssertNil(service.whisper)
        XCTAssertTrue(service.isModelReady)

        let preparation = try XCTUnwrap(service.scheduleDictationPreparationIfNeeded())
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            service.transcribe(audioFrames: Array(repeating: 0, count: 16_000)) { _ in
                continuation.resume()
            }
        }

        let ranOnSilence = await preparation.value
        XCTAssertFalse(ranOnSilence)
        XCTAssertNotNil(service.whisper)
        await fulfillment(of: [modelLoaded], timeout: 1.0)
    }

    func testPreparationReloadsAnUnloadedModelAndRunsItOnSilence() async throws {
        let modelURL = try makeModelFile()
        let service = WhisperService(
            modelPathResolver: { modelURL.path },
            voiceActivityDetectorFactory: { nil },
            whisperFactory: { _, params in Self.whisperWithoutModel(params) }
        )
        await service.preloadIfNeeded()
        XCTAssertNil(service.scheduleDictationPreparationIfNeeded())
        service.unloadModel()

        let ranOnSilence = await service.scheduleDictationPreparationIfNeeded()?.value

        XCTAssertEqual(ranOnSilence, true)
        XCTAssertNotNil(service.whisper)
    }

    func testCancelledRecordingLeavesReloadForTheNextDictation() async throws {
        let modelURL = try makeModelFile()
        let modelLoaded = expectation(description: "whisper factory invoked once")
        let service = WhisperService(
            modelPathResolver: { modelURL.path },
            voiceActivityDetectorFactory: { nil },
            whisperFactory: { _, params in
                modelLoaded.fulfill()
                return Self.whisperWithoutModel(params)
            }
        )

        service.prepareForDictation()
        service.cancelTranscription()
        XCTAssertTrue(service.isModelLoading)
        service.prepareForDictation()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            service.transcribe(audioFrames: Array(repeating: 0, count: 16_000)) { _ in
                continuation.resume()
            }
        }

        XCTAssertNotNil(service.whisper)
        await fulfillment(of: [modelLoaded], timeout: 1.0)
    }

    func testLanguageChosenWhileUnloadedAppliesToTheReload() async throws {
        let modelURL = try makeModelFile()
        let service = WhisperService(
            modelPathResolver: { modelURL.path },
            voiceActivityDetectorFactory: { nil },
            whisperFactory: { _, params in Self.whisperWithoutModel(params) }
        )
        await service.preloadIfNeeded()
        service.unloadModel()
        let language = DictationLanguage(rawValue: WhisperLanguage.french.rawValue)

        service.updateLanguage(language)
        await service.preloadIfNeeded()

        XCTAssertEqual(service.whisper?.params.language, .french)
    }

    func testModelLoadingLastsUntilTheLoadIsInstalled() async throws {
        let service = WhisperService(voiceActivityDetectorFactory: { nil })
        XCTAssertFalse(service.isModelLoading)

        service.warmup()
        XCTAssertTrue(service.isModelLoading)

        await service.preloadIfNeeded()
        XCTAssertFalse(service.isModelLoading)
    }

    private nonisolated static func whisperWithoutModel(_ params: WhisperParams) -> Whisper {
        let missingModelURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("keyvox-core-whisper-missing-\(UUID().uuidString).bin")
        return Whisper(fromFileURL: missingModelURL, withParams: params)
    }

    private func makeModelFile() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("keyvox-core-whisper-\(UUID().uuidString).bin")
        try Data([0x00]).write(to: url)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url
    }
}
