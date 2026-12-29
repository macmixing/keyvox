import llama
import XCTest
@testable import KeyVoxLocalInference

final class LlamaContextGrowthTests: XCTestCase {
    private static let initial = LlamaContextSize.initialTokenCount
    private static let configuration = LocalLanguageModelConfiguration(contextTokenLimit: initial * 8)

    private var files: TinyLlamaModelFiles!

    override func setUpWithError() throws {
        files = try TinyLlamaModelFiles()
    }

    override func tearDown() {
        files.remove()
    }

    func testContextGrowsOnceForALongRequestAndIsKept() throws {
        let model = LlamaLocalLanguageModel(modelURL: files.modelURL)
        let contexts = recordContexts(of: model)

        assertWritesEveryToken(model, outputTokenCount: 8)
        assertWritesEveryToken(model, outputTokenCount: Self.initial)
        assertWritesEveryToken(model, outputTokenCount: 8)

        XCTAssertEqual(contexts.sizes, [Self.initial, Self.initial * 2])
    }

    func testRequestThatExactlyFillsTheContextNeedsNoGrowth() throws {
        let model = LlamaLocalLanguageModel(modelURL: files.modelURL)
        let contexts = recordContexts(of: model)
        let promptTokenCount = try model.promptTokens(
            for: makeRequest(outputTokenCount: 1),
            configuration: Self.configuration
        ).count

        assertWritesEveryToken(model, outputTokenCount: Self.initial - promptTokenCount)
        XCTAssertEqual(contexts.sizes, [Self.initial])

        assertWritesEveryToken(model, outputTokenCount: Self.initial - promptTokenCount + 1)
        XCTAssertEqual(contexts.sizes, [Self.initial, Self.initial * 2])
    }

    func testRequestPastTheLimitGrowsNoFurtherThanTheLimit() throws {
        let model = LlamaLocalLanguageModel(modelURL: files.modelURL)
        let contexts = recordContexts(of: model)
        let configuration = LocalLanguageModelConfiguration(contextTokenLimit: Self.initial * 2)

        XCTAssertThrowsError(try generate(model, outputTokenCount: .max, configuration: configuration)) { error in
            guard case LocalLanguageModelError.decodeFailed = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
        XCTAssertEqual(contexts.sizes, [Self.initial, configuration.contextTokenLimit])
    }

    func testAdapterStaysAttachedAfterGrowth() {
        let model = LlamaLocalLanguageModel(modelURL: files.modelURL, adapterURL: files.adapterURL)
        let contexts = recordContexts(of: model)

        for outputTokenCount in [8, Self.initial] {
            XCTAssertThrowsError(try generate(model, outputTokenCount: outputTokenCount)) { error in
                XCTAssertEqual(error as? LocalLanguageModelError, .emptyOutput)
            }
        }
        XCTAssertEqual(contexts.sizes.count, 2)
    }

    func testFailedGrowthThrowsAndTheNextRequestLoadsAgain() {
        let model = LlamaLocalLanguageModel(modelURL: files.modelURL)
        let contexts = recordContexts(of: model) { Int($0.n_ctx) == Self.initial }

        assertWritesEveryToken(model, outputTokenCount: 8)
        XCTAssertThrowsError(try generate(model, outputTokenCount: Self.initial)) { error in
            XCTAssertEqual(error as? LocalLanguageModelError, .contextCreateFailed)
        }
        XCTAssertNil(model.loadedModel)
        assertWritesEveryToken(model, outputTokenCount: 8)
        XCTAssertEqual(contexts.sizes, [Self.initial, Self.initial * 2, Self.initial])
    }

    func testFailedGrowthOnGPUFallsBackToCPU() throws {
        let model = LlamaLocalLanguageModel(modelURL: files.modelURL)
        model.loadedModel = try makeModelMarkedAsOffloaded()
        let contexts = recordContexts(of: model) { !$0.offload_kqv }

        assertWritesEveryToken(model, outputTokenCount: Self.initial)
        assertWritesEveryToken(model, outputTokenCount: 8)

        XCTAssertEqual(contexts.sizes, [Self.initial * 2, Self.initial * 2])
        XCTAssertEqual(contexts.requests.map(\.offload_kqv), [true, false])
        XCTAssertEqual(model.loadedModel?.gpuLayerCount, 0)
    }

    func testCancellingDuringGrowthStopsTheRequestAndKeepsTheModelUsable() {
        let model = LlamaLocalLanguageModel(modelURL: files.modelURL)
        let cancellation = LocalInferenceCancellationToken()
        _ = recordContexts(of: model) {
            if Int($0.n_ctx) > Self.initial { cancellation.cancel() }
            return true
        }

        XCTAssertThrowsError(
            try generate(model, outputTokenCount: Self.initial, cancellation: cancellation)
        ) { error in
            XCTAssertEqual(error as? LocalLanguageModelError, .cancelled)
        }
        assertWritesEveryToken(model, outputTokenCount: Self.initial)
    }

    /// Filling the whole output proves that every token had room; a context that is too small fails to decode instead.
    private func assertWritesEveryToken(
        _ model: LlamaLocalLanguageModel,
        outputTokenCount: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(
            try generate(model, outputTokenCount: outputTokenCount), file: file, line: line
        ) { error in
            XCTAssertEqual(
                error as? LocalLanguageModelError,
                .outputTruncated(maximumTokenCount: outputTokenCount),
                file: file,
                line: line
            )
        }
    }

    @discardableResult
    private func generate(
        _ model: LlamaLocalLanguageModel,
        outputTokenCount: Int,
        configuration: LocalLanguageModelConfiguration = configuration,
        cancellation: LocalInferenceCancellationToken = LocalInferenceCancellationToken()
    ) throws -> LocalLanguageModelGenerationResult {
        try model.generateSynchronously(
            makeRequest(outputTokenCount: outputTokenCount),
            configuration: configuration,
            cancellation: cancellation
        )
    }

    private func makeRequest(outputTokenCount: Int) -> LocalLanguageModelGenerationRequest {
        LocalLanguageModelGenerationRequest(
            prompt: "prompt",
            maximumTokenCount: outputTokenCount,
            usesChatTemplate: false,
            addsSpecialTokens: false
        )
    }

    private func recordContexts(
        of model: LlamaLocalLanguageModel,
        succeeding canCreate: @escaping (llama_context_params) -> Bool = { _ in true }
    ) -> ContextRecorder {
        let recorder = ContextRecorder(canCreate: canCreate)
        model.contextFactory = recorder
        return recorder
    }

    /// Tests never offload to the GPU, so this stands in for a model that did.
    private func makeModelMarkedAsOffloaded() throws -> LlamaLoadedModel {
        var modelParameters = llama_model_default_params()
        modelParameters.n_gpu_layers = 0
        var contextParameters = llama_context_default_params()
        contextParameters.n_ctx = UInt32(Self.initial)
        contextParameters.offload_kqv = false
        contextParameters.op_offload = false
        _ = LlamaLocalLanguageModel.initializeCoreRuntime
        let llamaModel = try XCTUnwrap(llama_model_load_from_file(files.modelURL.path, modelParameters))
        return LlamaLoadedModel(
            model: llamaModel,
            context: try XCTUnwrap(llama_init_from_model(llamaModel, contextParameters)),
            vocab: llama_model_get_vocab(llamaModel),
            adapter: nil,
            gpuLayerCount: -1,
            canDraft: false,
            lastLoadDuration: nil
        )
    }
}

private final class ContextRecorder: LlamaContextFactory {
    private(set) var requests: [llama_context_params] = []
    private let canCreate: (llama_context_params) -> Bool
    var sizes: [Int] { requests.map { Int($0.n_ctx) } }

    init(canCreate: @escaping (llama_context_params) -> Bool) {
        self.canCreate = canCreate
    }

    override func makeContext(model: OpaquePointer, parameters: llama_context_params) -> OpaquePointer? {
        requests.append(parameters)
        return canCreate(parameters) ? super.makeContext(model: model, parameters: parameters) : nil
    }
}
