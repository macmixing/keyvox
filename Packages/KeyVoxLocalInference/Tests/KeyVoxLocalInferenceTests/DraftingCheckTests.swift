import XCTest
@testable import KeyVoxLocalInference

final class DraftingCheckTests: XCTestCase {
    private static let source = (1...90).map(Int32.init)

    func testPassesOnlyWhenPassesRoundAsMeasured() throws {
        let usual = DraftingCheck.largestLeadChange / 2
        let large = DraftingCheck.largestLeadChange * 2

        XCTAssertTrue(try passes(narrowDrift: usual, wideDrift: usual))
        XCTAssertFalse(try passes(narrowDrift: large, wideDrift: usual))
        XCTAssertFalse(try passes(narrowDrift: usual, wideDrift: large))
    }

    func testAnyDifferenceInExactPassesFails() throws {
        XCTAssertFalse(try passes(narrowDrift: 0, wideDrift: 0, exactDrift: 0.001))
    }

    func testDraftingNeedsEveryLayerOnTheGPUAndRoomForTheCheck() {
        let roomy = LocalLanguageModelConfiguration(contextTokenLimit: 512, batchTokenCount: DraftingCheck.tokenCount)
        let tight = LocalLanguageModelConfiguration(contextTokenLimit: 512, batchTokenCount: DraftingCheck.tokenCount - 1)

        XCTAssertFalse(LlamaLocalLanguageModel.canDraft(configuration: roomy, gpuLayerCount: 0))
        XCTAssertFalse(LlamaLocalLanguageModel.canDraft(configuration: roomy, gpuLayerCount: 12))
        XCTAssertFalse(LlamaLocalLanguageModel.canDraft(configuration: tight, gpuLayerCount: -1))
        #if os(macOS) && arch(arm64)
        XCTAssertTrue(LlamaLocalLanguageModel.canDraft(configuration: roomy, gpuLayerCount: -1))
        #endif
    }

    /// Without the patch the text stays right and only the speed is lost, so nothing else would show it.
    func testVendoredMacBinaryHasTheSingleTokenKernelSwitch() {
        #if os(macOS) && arch(arm64)
        let everyImage = UnsafeMutableRawPointer(bitPattern: -2)
        XCTAssertNotNil(dlsym(everyImage, "ggml_metal_set_single_token_kernels"))
        #endif
    }

    private func passes(narrowDrift: Float, wideDrift: Float, exactDrift: Float = 0) throws -> Bool {
        let model = SyntheticReplyModel(
            seed: 1,
            source: Self.source,
            promptCount: 40,
            narrowDrift: narrowDrift,
            wideDrift: wideDrift,
            exactDrift: exactDrift
        )
        return try DraftingCheck(runtime: model, vocabularyCount: 10_000).passes()
    }
}
