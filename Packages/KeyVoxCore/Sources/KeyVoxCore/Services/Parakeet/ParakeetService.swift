import Foundation
import KeyVoxState
import KeyVoxParakeet
import KeyVoxVoiceActivity

@MainActor
public final class ParakeetService: StatePublishing, DictationProvider, DictionaryCheckingProvider {
    typealias ParakeetLoader = (_ modelURL: URL) throws -> Parakeet?
    typealias VoiceActivityAnalyzerFactory = () -> (any VoiceActivityAnalyzing)?

    struct WarmupHandle {
        let id: UUID
        let task: Task<Parakeet?, Never>
    }

    struct VoiceActivityWarmupHandle {
        let id: UUID
        let task: Task<(any VoiceActivityAnalyzing)?, Never>
    }

    @StateValue public internal(set) var isTranscribing = false
    @StateValue public internal(set) var transcriptionText = ""
    @StateValue public internal(set) var lastResultWasLikelyNoSpeech = false

    private let modelURLResolver: () -> URL?
    let parakeetLoader: ParakeetLoader
    let voiceActivityAnalyzerFactory: VoiceActivityAnalyzerFactory
    private var activeTranscriptionRequestID = UUID()
    var warmupHandle: WarmupHandle?
    var voiceActivityWarmupHandle: VoiceActivityWarmupHandle?

    var parakeet: Parakeet?
    var transcriptionTask: Task<Void, Never>?
    var voiceActivityAnalyzer: (any VoiceActivityAnalyzing)?
    let paragraphChunker = AudioParagraphChunker()

    public init(modelURLResolver: @escaping () -> URL? = { nil }) {
        self.modelURLResolver = modelURLResolver
        self.parakeetLoader = Self.makeParakeet
        self.voiceActivityAnalyzerFactory = { VoiceActivityDetector() }
    }

    init(
        modelURLResolver: @escaping () -> URL? = { nil },
        parakeetLoader: @escaping ParakeetLoader,
        voiceActivityAnalyzerFactory: @escaping VoiceActivityAnalyzerFactory = { VoiceActivityDetector() }
    ) {
        self.modelURLResolver = modelURLResolver
        self.parakeetLoader = parakeetLoader
        self.voiceActivityAnalyzerFactory = voiceActivityAnalyzerFactory
    }

    public var isModelReady: Bool {
        guard let modelURL = resolvedModelURL() else { return false }
        return FileManager.default.fileExists(atPath: modelURL.path)
    }

    public var isModelLoaded: Bool {
        parakeet != nil
    }

    public func cancelTranscription() {
        transcriptionTask?.cancel()
        transcriptionTask = nil
        activeTranscriptionRequestID = UUID()
        isTranscribing = false
        parakeet?.cancelCurrentTranscription()
    }

    public func updateDictionaryHintPrompt(_ prompt: String) {
    }

    func resolvedModelURL() -> URL? {
        modelURLResolver()
    }

    func beginTranscriptionRequest() -> UUID {
        let requestID = UUID()
        activeTranscriptionRequestID = requestID
        return requestID
    }

    func isCurrentRequest(_ requestID: UUID) -> Bool {
        activeTranscriptionRequestID == requestID
    }

    func finishCancelledRequest(_ requestID: UUID) {
        guard isCurrentRequest(requestID) else { return }
        transcriptionTask = nil
        isTranscribing = false
    }

    func finishEmptyRequest(
        _ requestID: UUID,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    ) {
        guard isCurrentRequest(requestID) else { return }
        transcriptionTask = nil
        isTranscribing = false
        lastResultWasLikelyNoSpeech = true
        transcriptionText = ""
        completion(TranscriptionProviderResult(
            text: "",
            languageCode: nil,
            paragraphsText: nil,
            inlineText: nil
        ))
    }

    func finishSuccessfulRequest(
        _ requestID: UUID,
        finalText: String,
        paragraphsText: String? = nil,
        inlineText: String? = nil,
        likelyNoSpeech: Bool,
        detectedLanguageCode: String?,
        dictionaryFindings: DictionaryCheckFindings = .none,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    ) {
        guard isCurrentRequest(requestID) else { return }
        transcriptionTask = nil
        isTranscribing = false
        lastResultWasLikelyNoSpeech = likelyNoSpeech
        transcriptionText = finalText
        completion(TranscriptionProviderResult(
            text: finalText,
            languageCode: detectedLanguageCode,
            paragraphsText: paragraphsText,
            inlineText: inlineText,
            dictionaryFindings: dictionaryFindings
        ))
    }

    func finishFailedRequest(
        _ requestID: UUID,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    ) {
        guard isCurrentRequest(requestID) else { return }
        transcriptionTask = nil
        isTranscribing = false
        lastResultWasLikelyNoSpeech = false
        completion(nil)
    }
}
