import Combine
import KeyVoxCore
import XCTest
@testable import KeyVox

@MainActor
final class SpeechModelReadinessBindingTests: XCTestCase {
    func testOnlyActiveProviderLoadsWhenBothModelsAreInstalledAtLaunch() async {
        let harness = SpeechModelReadinessHarness(whisperReady: true, parakeetReady: true)
        harness.router.replaceActiveProvider(with: harness.parakeet)

        harness.bind()
        await harness.deliverReadiness()

        XCTAssertTrue(harness.parakeet.isLoaded)
        XCTAssertFalse(harness.whisper.isLoaded)
    }

    func testInactiveProviderLoadsOnceSwitchedTo() async {
        let harness = SpeechModelReadinessHarness(whisperReady: true, parakeetReady: true)
        harness.bind()
        await harness.deliverReadiness()
        XCTAssertFalse(harness.parakeet.isLoaded)

        harness.router.replaceActiveProvider(with: harness.parakeet)

        XCTAssertTrue(harness.parakeet.isLoaded)
        XCTAssertFalse(harness.whisper.isLoaded)
    }

    func testProviderSelectedBeforeItsModelIsReadyLoadsWhenReady() async {
        let harness = SpeechModelReadinessHarness(whisperReady: true, parakeetReady: false)
        harness.router.replaceActiveProvider(with: harness.parakeet)
        harness.bind()
        await harness.deliverReadiness()
        XCTAssertFalse(harness.parakeet.isLoaded)

        harness.setParakeetReady(true)
        await harness.deliverReadiness()

        XCTAssertTrue(harness.parakeet.isLoaded)
        XCTAssertFalse(harness.whisper.isLoaded)
    }

    func testRemovedModelUnloadsOnlyItsOwnProvider() async {
        let harness = SpeechModelReadinessHarness(whisperReady: true, parakeetReady: true)
        harness.bind()
        await harness.deliverReadiness()
        harness.parakeet.warmup()

        harness.setParakeetReady(false)
        await harness.deliverReadiness()

        XCTAssertFalse(harness.parakeet.isLoaded)
        XCTAssertTrue(harness.whisper.isLoaded)
    }

    func testRemovedActiveModelUnloads() async {
        let harness = SpeechModelReadinessHarness(whisperReady: true, parakeetReady: true)
        harness.bind()
        await harness.deliverReadiness()

        harness.setWhisperReady(false)
        await harness.deliverReadiness()

        XCTAssertFalse(harness.whisper.isLoaded)
        XCTAssertFalse(harness.parakeet.isLoaded)
    }
}

@MainActor
private final class SpeechModelReadinessHarness {
    let whisper = LoadTrackingDictationProvider()
    let parakeet = LoadTrackingDictationProvider()
    let router: SwitchableDictationProvider

    private let whisperReadiness: CurrentValueSubject<Bool, Never>
    private let parakeetReadiness: CurrentValueSubject<Bool, Never>
    private var cancellables = Set<AnyCancellable>()

    init(whisperReady: Bool, parakeetReady: Bool) {
        whisper.isModelReady = whisperReady
        parakeet.isModelReady = parakeetReady
        whisperReadiness = CurrentValueSubject(whisperReady)
        parakeetReadiness = CurrentValueSubject(parakeetReady)
        router = SwitchableDictationProvider(initialProvider: whisper)
    }

    func bind() {
        SpeechModelReadinessBinding.bind(whisperReadiness, provider: whisper, activeProvider: router)
            .store(in: &cancellables)
        SpeechModelReadinessBinding.bind(parakeetReadiness, provider: parakeet, activeProvider: router)
            .store(in: &cancellables)
    }

    func setWhisperReady(_ isReady: Bool) {
        whisper.isModelReady = isReady
        whisperReadiness.send(isReady)
    }

    func setParakeetReady(_ isReady: Bool) {
        parakeet.isModelReady = isReady
        parakeetReadiness.send(isReady)
    }

    /// Readiness arrives through the main queue, so work queued behind it runs after delivery.
    func deliverReadiness() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
}

@MainActor
private final class LoadTrackingDictationProvider: DictationProvider {
    var isModelReady = false
    private(set) var isLoaded = false
    let lastResultWasLikelyNoSpeech = false

    func transcribe(
        audioFrames: [Float],
        useDictionaryHintPrompt: Bool,
        enableAutoParagraphs: Bool,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    ) {
        completion(nil)
    }

    func cancelTranscription() {}
    func updateDictionaryHintPrompt(_ prompt: String) {}

    func warmup() {
        isLoaded = isModelReady
    }

    func unloadModel() {
        isLoaded = false
    }
}
