import KeyVoxCore
import XCTest
@testable import KeyVox

@MainActor
final class DictationDeliveryGateTests: XCTestCase {
    func testDictationCancelledDuringItsRewriteIsNeverDelivered() async {
        let harness = PipelineHarness()
        let id = UUID()

        harness.start(id)
        await harness.waitForRewrite()
        harness.gate.cancel()
        harness.finishNextRewrite()
        await harness.waitForResults(1)

        XCTAssertTrue(harness.deliveredIDs.isEmpty)
        XCTAssertEqual(harness.acceptedResults[id], false)
    }

    func testCancelledRewriteFinishingDuringANewerDictationLeavesItAlone() async {
        let harness = PipelineHarness()
        let cancelled = UUID()
        let newer = UUID()

        harness.start(cancelled)
        await harness.waitForRewrite()
        harness.gate.cancel()
        harness.start(newer)
        await harness.waitForRewrite(count: 2)
        harness.finishNextRewrite()
        await harness.waitForResults(1)

        XCTAssertTrue(harness.deliveredIDs.isEmpty)
        XCTAssertFalse(harness.gate.end(cancelled))
        XCTAssertTrue(harness.gate.isActive(newer))

        harness.finishNextRewrite()
        await harness.waitForResults(2)

        XCTAssertEqual(harness.deliveredIDs, [newer])
        XCTAssertEqual(harness.acceptedResults, [cancelled: false, newer: true])
        XCTAssertTrue(harness.gate.end(newer))
    }

    func testDictationCancelledAfterItsTextWasInsertedStillCounts() {
        var gate = DictationDeliveryGate()
        let id = UUID()

        gate.begin(id)
        XCTAssertTrue(gate.claimDelivery(id))
        gate.cancel()

        XCTAssertTrue(gate.acceptResult(id))
        XCTAssertFalse(gate.end(id))
    }
}

/// Runs the real dictation pipeline with rewrites that finish only when told to.
@MainActor
private final class PipelineHarness {
    var gate = DictationDeliveryGate()
    private(set) var deliveredIDs: [UUID] = []
    private(set) var acceptedResults: [UUID: Bool] = [:]
    private var startedRewrites = 0
    private var rewrites: [CheckedContinuation<Void, Never>] = []
    private lazy var pipeline = DictationPipeline(
        transcriptionProvider: ImmediateTranscriptionProvider(),
        postProcessor: TranscriptionPostProcessor(),
        dictionaryEntriesProvider: { [] },
        autoParagraphsEnabledProvider: { false },
        listFormattingEnabledProvider: { false },
        listRenderModeProvider: { .multiline },
        recordSpokenWords: { _ in },
        pasteText: { _ in },
        outputDeliveryHandler: { [weak self] delivery in
            guard let self, self.gate.claimDelivery(delivery.id) else { return }
            self.deliveredIDs.append(delivery.id)
        },
        processOutputTextWithContext: { [weak self] context in
            await withCheckedContinuation { continuation in
                self?.rewrites.append(continuation)
                self?.startedRewrites += 1
            }
            return .unchanged(context.baseText)
        }
    )

    func start(_ id: UUID) {
        gate.begin(id)
        pipeline.run(audioFrames: [0], useDictionaryHintPrompt: false, utteranceID: id) { [self] result in
            acceptedResults[result.id] = gate.acceptResult(result.id)
        }
    }

    func finishNextRewrite() {
        rewrites.removeFirst().resume()
    }

    func waitForRewrite(count: Int = 1) async {
        await wait { self.startedRewrites == count }
    }

    func waitForResults(_ count: Int) async {
        await wait { self.acceptedResults.count == count }
    }

    private func wait(for condition: @escaping () -> Bool) async {
        do {
            try await waitForCondition(timeout: 10) { condition() }
        } catch {
            XCTFail("Timed out: \(error)")
        }
    }
}

@MainActor
private final class ImmediateTranscriptionProvider: DictationTranscriptionProviding {
    let lastResultWasLikelyNoSpeech = false

    func transcribe(
        audioFrames: [Float],
        useDictionaryHintPrompt: Bool,
        enableAutoParagraphs: Bool,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    ) {
        completion(TranscriptionProviderResult(
            text: "hello there",
            languageCode: "en",
            paragraphsText: nil,
            inlineText: nil
        ))
    }
}
