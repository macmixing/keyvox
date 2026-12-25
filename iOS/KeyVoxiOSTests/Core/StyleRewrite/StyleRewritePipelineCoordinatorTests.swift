import Foundation
import KeyVoxStyleRewrite
import Testing
@testable import KeyVox_iOS

@MainActor
struct StyleRewritePipelineCoordinatorTests {
    @Test func restyleDeliversItsResponseBeforeReleasingTheModel() async {
        let harness = StyleRewriteCoordinatorHarness()

        await harness.restyle()

        #expect(harness.events == [.delivered, .released])
        #expect(harness.responses.first?.text == harness.transformer.resultText)
    }

    @Test func failedRestyleReleasesTheModel() async {
        let harness = StyleRewriteCoordinatorHarness()
        harness.transformer.errors = [
            TextTransformErrorSummary(chunkIndex: nil, message: "failed", errorCode: .generationFailed)
        ]

        await harness.restyle()

        #expect(harness.responses.first?.errorMessage != nil)
        #expect(harness.events == [.delivered, .released])
    }

    @Test func cancelledRestyleReleasesTheModel() async {
        let harness = StyleRewriteCoordinatorHarness()
        let restyle = Task { await harness.restyle() }
        harness.transformer.duringTransform = {
            restyle.cancel()
            #expect(Task.isCancelled)
        }

        await restyle.value

        #expect(harness.releaseCount == 1)
    }

    @Test func restyleDuringARecordingLeavesThePrewarmedModelToTheDictation() async {
        let harness = StyleRewriteCoordinatorHarness()
        harness.coordinator.prewarmForUpcomingDictationIfNeeded()

        await harness.restyle()
        #expect(harness.releaseCount == 0)

        _ = await harness.coordinator.processOutputText("dictation")
        #expect(harness.releaseCount == 0)

        await harness.coordinator.releasePrewarmSession(reason: "test")
        #expect(harness.releaseCount == 1)
    }

    @Test func recordingStartingWithTheRestyleResponseKeepsItsPrewarmedModel() async {
        let harness = StyleRewriteCoordinatorHarness()

        await harness.restyle {
            harness.coordinator.prewarmForUpcomingDictationIfNeeded()
        }

        #expect(harness.events == [.delivered])
    }

    @Test func dictationEndingDuringARestyleLeavesTheModelToTheRestyle() async {
        let harness = StyleRewriteCoordinatorHarness()
        harness.transformer.duringTransform = {
            harness.coordinator.prewarmForUpcomingDictationIfNeeded()
            await harness.coordinator.releasePrewarmSession(reason: "test")
            #expect(harness.releaseCount == 0)
        }

        await harness.restyle()

        #expect(harness.events == [.delivered, .released])
    }

    @Test func overlappingRestylesReleaseTheModelOnceWithTheLastOne() async {
        let harness = StyleRewriteCoordinatorHarness()
        harness.transformer.duringTransform = {
            await harness.restyle()
            #expect(harness.releaseCount == 0)
        }

        await harness.restyle()

        #expect(harness.events == [.delivered, .delivered, .released])
    }

    @Test func releasingTheModelDoesNotWaitForAnUnfinishedRestyle() async {
        let harness = StyleRewriteCoordinatorHarness()
        harness.transformer.duringTransform = {
            await harness.coordinator.releaseModel(reason: "test")
            #expect(harness.releaseCount == 1)
        }

        await harness.restyle()
    }

    @Test func dictationCancelledDuringItsRewriteReleasesTheModel() async {
        let harness = StyleRewriteCoordinatorHarness()
        harness.transformer.duringTransform = {
            await harness.coordinator.releasePrewarmSession(reason: "test")
            #expect(harness.releaseCount == 1)
        }

        _ = await harness.coordinator.processOutputText("dictation")
    }

    @Test func restyleTakesOverTheModelPreparedForIt() async {
        let harness = StyleRewriteCoordinatorHarness()
        harness.prepareRestyle()
        #expect(harness.transformer.prewarmCount == 1)

        await harness.restyle()

        #expect(harness.events == [.delivered, .released])
    }

    @Test(.timeLimit(.minutes(1)))
    func preparedModelIsReleasedWhenNoRestyleComes() async {
        let harness = StyleRewriteCoordinatorHarness(expectedRestyleTimeLimit: .milliseconds(100))
        harness.prepareRestyle()

        while harness.releaseCount == 0, !Task.isCancelled {
            await Task.yield()
        }

        #expect(harness.events == [.released])
    }

    @Test func preparationDeliveredTooLateLoadsNothing() {
        let harness = StyleRewriteCoordinatorHarness()

        harness.prepareRestyle(createdAt: Date(timeIntervalSinceNow: -3600))

        #expect(harness.transformer.prewarmCount == 0)
    }

    @Test func preparingARestyleLeavesADictationsModelAlone() async {
        let harness = StyleRewriteCoordinatorHarness()
        harness.coordinator.prewarmForUpcomingDictationIfNeeded()

        harness.prepareRestyle()
        #expect(harness.transformer.prewarmCount == 1)

        await harness.coordinator.releasePrewarmSession(reason: "test")
        #expect(harness.releaseCount == 1)
    }

    @Test func restyleFinishingDuringADictationRewriteLeavesTheModelToTheDictation() async {
        let harness = StyleRewriteCoordinatorHarness()
        harness.transformer.duringTransform = {
            await harness.restyle()
            #expect(harness.releaseCount == 0)
        }

        _ = await harness.coordinator.processOutputText("dictation")
        await harness.coordinator.releasePrewarmSession(reason: "test")

        #expect(harness.releaseCount == 1)
    }
}

@MainActor
private final class StyleRewriteCoordinatorHarness {
    enum Event: Equatable {
        case delivered
        case released
    }

    let transformer = StubDictationTextTransformer()
    private let expectedRestyleTimeLimit: Duration
    private(set) var events: [Event] = []
    private(set) var responses: [KeyVox_iOS.KeyVoxStyleRewriteIPCResponse] = []
    private(set) lazy var coordinator = StyleRewritePipelineCoordinator(
        selectedStyleProvider: { .casual },
        artifactStore: StyleRewriteLatestArtifactStore(defaults: nil),
        textTransformer: transformer,
        releaseResources: { [unowned self] _ in events.append(.released) },
        expectedRestyleTimeLimit: expectedRestyleTimeLimit
    )

    init(expectedRestyleTimeLimit: Duration = .seconds(60)) {
        self.expectedRestyleTimeLimit = expectedRestyleTimeLimit
    }

    var releaseCount: Int {
        events.count { $0 == .released }
    }

    func prepareRestyle(createdAt: Date = Date()) {
        coordinator.prepareForKeyboardStyleRewrite(
            KeyVox_iOS.KeyVoxStyleRewriteIPCPreparation(
                styleIdentifier: StyleRewriteStyle.casual.styleIdentifier,
                createdAt: createdAt
            )
        )
    }

    func restyle(onDelivery: @MainActor () -> Void = {}) async {
        let request = KeyVox_iOS.KeyVoxStyleRewriteIPCRequest(
            id: UUID(),
            styleIdentifier: StyleRewriteStyle.casual.styleIdentifier,
            baseText: "restyle",
            createdAt: Date()
        )
        await coordinator.answerKeyboardStyleRewriteRequest(request) { response in
            responses.append(response)
            events.append(.delivered)
            onDelivery()
        }
    }
}

@MainActor
private final class StubDictationTextTransformer: DictationTextTransforming {
    let resultText = "rewritten"
    var errors: [TextTransformErrorSummary] = []
    private(set) var prewarmCount = 0
    /// Runs once, inside the next transform.
    var duringTransform: (@MainActor () async -> Void)?

    func prewarm(request: TextTransformRequest) {
        prewarmCount += 1
    }

    func transform(_ request: TextTransformRequest) async -> TextTransformResult {
        let duringTransform = duringTransform
        self.duringTransform = nil
        await duringTransform?()
        return TextTransformResult(
            originalText: request.baseText,
            finalText: resultText,
            styleIdentifier: request.styleIdentifier,
            duration: 0,
            chunkCount: 1,
            applied: errors.isEmpty,
            chunkTimings: [],
            errors: errors
        )
    }
}
