import XCTest
import KeyVoxCore
import KeyVoxStyleRewrite
@testable import KeyVox

@MainActor
final class MacVibesCoordinatorTests: XCTestCase {
    func testMissingModelResolvesSelectedVibeToNoneAndLeavesTextUnchanged() async {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettingsStore(defaults: defaults)
        settings.selectedVibe = .polished
        let transformer = FakeDictationTextTransformer()
        let coordinator = MacVibesCoordinator(
            appSettings: settings,
            textTransformer: transformer,
            isModelReady: { false }
        )

        let result = await coordinator.transform("hello", style: .polished)

        XCTAssertEqual(coordinator.selectedVibe, .none)
        XCTAssertEqual(settings.selectedVibe, .polished)
        XCTAssertEqual(result.finalText, "hello")
        XCTAssertEqual(result.styleIdentifier, StyleRewriteStyle.none.styleIdentifier)
        XCTAssertEqual(transformer.transformRequests.count, 0)
    }

    func testReadyModelTransformsSelectedVibe() async {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettingsStore(defaults: defaults)
        settings.selectedVibe = .casual
        let transformer = FakeDictationTextTransformer()
        transformer.resultText = "clean hello"
        let coordinator = MacVibesCoordinator(
            appSettings: settings,
            textTransformer: transformer,
            isModelReady: { true }
        )

        let result = await coordinator.processOutputText("hello")

        XCTAssertEqual(coordinator.selectedVibe, .casual)
        XCTAssertEqual(result.text, "clean hello")
        XCTAssertEqual(result.styleIdentifier, StyleRewriteStyle.casual.styleIdentifier)
        XCTAssertEqual(transformer.transformRequests.map(\.styleIdentifier), [StyleRewriteStyle.casual.styleIdentifier])
    }

    func testProcessOutputTextPassesDeterministicVariantsToTransformerRequest() async {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettingsStore(defaults: defaults)
        settings.selectedVibe = .casual
        let transformer = FakeDictationTextTransformer()
        let coordinator = MacVibesCoordinator(
            appSettings: settings,
            textTransformer: transformer,
            isModelReady: { true }
        )
        let context = DictationPipelineTextProcessingContext(
            rawText: "That's version one dot two dot seven.",
            baseText: "That's version:\n\n1. Dot\n2. Dot seven",
            baseParagraphsEnabled: true,
            baseListsEnabled: true,
            deterministicVariants: [
                DictationPipelineResult.DeterministicTextVariant(
                    paragraphsEnabled: false,
                    listsEnabled: false,
                    text: "That's version one dot two dot seven"
                )
            ]
        )

        _ = await coordinator.processOutputText(context)

        XCTAssertEqual(transformer.transformRequests.count, 1)
        XCTAssertEqual(
            transformer.transformRequests[0].deterministicVariants,
            [
                StyleRewriteInputVariant(
                    paragraphsEnabled: false,
                    listsEnabled: false,
                    text: "That's version one dot two dot seven"
                )
            ]
        )
    }

    func testEveryRewriteGetsTheCurrentDictionary() async {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettingsStore(defaults: defaults)
        settings.selectedVibe = .casual
        let transformer = FakeDictationTextTransformer()
        var dictionaryEntries = ["Brenlow"]
        let coordinator = MacVibesCoordinator(
            appSettings: settings,
            textTransformer: transformer,
            dictionaryEntries: { dictionaryEntries },
            isModelReady: { true }
        )

        _ = await coordinator.processOutputText("hello")
        dictionaryEntries.append("PlotRidge")
        _ = await coordinator.transform("hello", style: .polished)

        XCTAssertEqual(transformer.transformRequests.map(\.dictionaryEntries), [["Brenlow"], ["Brenlow", "PlotRidge"]])
    }

    func testDictationEndingWithoutTransformReleasesModel() async {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let released = expectation(description: "model released")
        let coordinator = makeCoordinator(defaults: defaults) { released.fulfill() }

        coordinator.prewarmForUpcomingDictationIfNeeded()
        coordinator.endDictation()

        await fulfillment(of: [released])
    }

    func testPendingReleaseLeavesModelForNewDictation() async {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var releaseCount = 0
        let released = expectation(description: "model released")
        let coordinator = makeCoordinator(defaults: defaults) {
            releaseCount += 1
            released.fulfill()
        }

        coordinator.prewarmForUpcomingDictationIfNeeded()
        coordinator.endDictation()
        coordinator.prewarmForUpcomingDictationIfNeeded()
        await Task { @MainActor in }.value
        _ = await coordinator.processOutputText("hello")
        XCTAssertEqual(releaseCount, 0)

        coordinator.endDictation()
        await fulfillment(of: [released])
        XCTAssertEqual(releaseCount, 1)
    }

    func testDictationEndingLeavesModelForTransformInFlight() async {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let transformer = FakeDictationTextTransformer()
        var releaseCount = 0
        let coordinator = makeCoordinator(defaults: defaults, textTransformer: transformer) {
            releaseCount += 1
        }
        transformer.duringTransform = {
            coordinator.prewarmForUpcomingDictationIfNeeded()
            coordinator.endDictation()
            await coordinator.releasePrewarmSession(reason: "test")
            XCTAssertEqual(releaseCount, 0)
        }

        _ = await coordinator.transform("hello", style: .casual)
        await coordinator.releasePrewarmSession(reason: "test")

        XCTAssertGreaterThan(releaseCount, 0)
    }

    func testDictationHandedToFormattingKeepsModelUntilFormattingReleasesIt() async {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var releaseCount = 0
        let coordinator = makeCoordinator(defaults: defaults) { releaseCount += 1 }

        coordinator.prewarmForUpcomingDictationIfNeeded()
        coordinator.handDictationModelToFormatting()
        coordinator.endDictation()
        await Task { @MainActor in }.value
        _ = await coordinator.transform("hello", style: .casual)
        XCTAssertEqual(releaseCount, 0)

        await coordinator.releasePrewarmSession(reason: "test")
        XCTAssertEqual(releaseCount, 1)
    }

    func testAdvanceSelectedVibeIsBlockedWhenModelIsMissing() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettingsStore(defaults: defaults)
        settings.selectedVibe = .chill
        let coordinator = MacVibesCoordinator(
            appSettings: settings,
            textTransformer: FakeDictationTextTransformer(),
            isModelReady: { false }
        )

        XCTAssertEqual(coordinator.advanceSelectedVibe(), .none)
        XCTAssertEqual(settings.selectedVibe, .chill)
    }

    private func makeCoordinator(
        defaults: UserDefaults,
        textTransformer: (any DictationTextTransforming)? = nil,
        onRelease: @escaping @MainActor () -> Void
    ) -> MacVibesCoordinator {
        let settings = AppSettingsStore(defaults: defaults)
        settings.selectedVibe = .casual
        return MacVibesCoordinator(
            appSettings: settings,
            textTransformer: textTransformer ?? FakeDictationTextTransformer(),
            isModelReady: { true },
            releaseResources: { _ in onRelease() }
        )
    }

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "MacVibesCoordinatorTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }
}

@MainActor
private final class FakeDictationTextTransformer: DictationTextTransforming {
    var resultText = "rewritten"
    var duringTransform: (@MainActor () async -> Void)?
    private(set) var prewarmRequests: [TextTransformRequest] = []
    private(set) var transformRequests: [TextTransformRequest] = []

    func prewarm(request: TextTransformRequest) {
        prewarmRequests.append(request)
    }

    func transform(_ request: TextTransformRequest) async -> TextTransformResult {
        transformRequests.append(request)
        await duringTransform?()
        return TextTransformResult(
            originalText: request.baseText,
            finalText: resultText,
            styleIdentifier: request.styleIdentifier,
            duration: 0,
            chunkCount: request.baseText.isEmpty ? 0 : 1,
            applied: resultText != request.baseText,
            chunkTimings: [],
            errors: [],
            processingMode: "fake"
        )
    }
}
