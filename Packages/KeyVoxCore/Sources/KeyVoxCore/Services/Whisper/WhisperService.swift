import Foundation
import KeyVoxLinguistics
import KeyVoxWhisper
import KeyVoxVoiceActivity
import KeyVoxState

@MainActor
public class WhisperService: StatePublishing, DictationProvider, DictionaryCheckingProvider {
    struct WarmupResult {
        let voiceActivityDetector: VoiceActivityDetector?
        let whisper: Whisper?
    }

    struct WarmupHandle {
        let id: UUID
        let task: Task<WarmupResult, Never>
    }

    @StateValue public internal(set) var isTranscribing = false
    @StateValue public internal(set) var transcriptionText = ""
    @StateValue public internal(set) var lastResultWasLikelyNoSpeech = false

    let voiceActivityDetectorFactory: () -> VoiceActivityDetector?
    let whisperFactory: (URL, WhisperParams) -> Whisper
    let linguisticAnalyzer: any LinguisticAnalyzing
    private let modelPathResolver: () -> String?
    private var activeTranscriptionRequestID = UUID()

    var whisper: Whisper?
    var configuredLanguage = DictationLanguage.automatic
    var dictionaryHintPrompt = ""
    let noSpeechSegmentProbabilityThreshold: Float = 0.72
    let noSpeechAverageProbabilityThreshold: Float = 0.80
    let paragraphChunker = AudioParagraphChunker()
    // Enabled by default; temporarily disable locally when validating phonetic matching without hint bias.
    let isPromptHintingEnabled = false
    let suspiciousShortResultMinChunkSeconds: Double = 1.35
    let suspiciousShortResultMaxWords = 2
    let suspiciousShortResultDensityMinChunkSeconds: Double = 8.0
    let suspiciousShortResultMaxWordsPerSecond: Double = 0.20
    let emptyResultRetryMinChunkSeconds: Double = 6.0
    let suspiciousShortResultMaxNoSpeechProbability: Float = 0.35
    let retryRelaxedLogprobThreshold: Float = -2.0

    var transcriptionTask: Task<Void, Never>?
    var voiceActivityDetector: VoiceActivityDetector?
    var warmupHandle: WarmupHandle?

    public init(
        modelPathResolver: @escaping () -> String? = { nil },
        voiceActivityDetectorFactory: @escaping () -> VoiceActivityDetector? = { VoiceActivityDetector() },
        whisperFactory: @escaping (URL, WhisperParams) -> Whisper = { Whisper(fromFileURL: $0, withParams: $1) },
        linguisticAnalyzer: any LinguisticAnalyzing = TextLinguistics.provider
    ) {
        self.modelPathResolver = modelPathResolver
        self.voiceActivityDetectorFactory = voiceActivityDetectorFactory
        self.whisperFactory = whisperFactory
        self.linguisticAnalyzer = linguisticAnalyzer
    }

    public var isModelReady: Bool {
        guard let modelPath = resolvedModelPath() else {
            return false
        }

        return FileManager.default.fileExists(atPath: modelPath)
    }

    public var isModelLoading: Bool {
        warmupHandle != nil
    }

    public func cancelTranscription() {
        transcriptionTask?.cancel()
        transcriptionTask = nil
        activeTranscriptionRequestID = UUID()
        isTranscribing = false
        whisper?.params.initialPrompt = isPromptHintingEnabled ? dictionaryHintPrompt : ""
        #if DEBUG
        print("WhisperService: Transcription cancelled.")
        #endif
    }

    public func updateDictionaryHintPrompt(_ prompt: String) {
        let cleanedPrompt = prompt
            .trimmingCharacters(in: .whitespacesAndNewlines)
        dictionaryHintPrompt = cleanedPrompt
        whisper?.params.initialPrompt = isPromptHintingEnabled ? cleanedPrompt : ""
    }

    func resolvedModelPath() -> String? {
        guard let modelPath = modelPathResolver()?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !modelPath.isEmpty else {
            return nil
        }

        return modelPath
    }

    func beginTranscriptionRequest() -> UUID {
        let requestID = UUID()
        activeTranscriptionRequestID = requestID
        return requestID
    }

    func isCurrentRequest(_ requestID: UUID) -> Bool {
        activeTranscriptionRequestID == requestID
    }

    func restoreDictionaryHintPromptIfNeeded(
        requestID: UUID,
        usedDictionaryHintPrompt: Bool
    ) {
        guard isCurrentRequest(requestID), !usedDictionaryHintPrompt else { return }
        whisper?.params.initialPrompt = isPromptHintingEnabled ? dictionaryHintPrompt : ""
    }

    func finishCancelledRequest(
        _ requestID: UUID,
        usedDictionaryHintPrompt: Bool
    ) {
        guard isCurrentRequest(requestID) else { return }
        transcriptionTask = nil
        isTranscribing = false
        restoreDictionaryHintPromptIfNeeded(
            requestID: requestID,
            usedDictionaryHintPrompt: usedDictionaryHintPrompt
        )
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
        usedDictionaryHintPrompt: Bool,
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
        restoreDictionaryHintPromptIfNeeded(
            requestID: requestID,
            usedDictionaryHintPrompt: usedDictionaryHintPrompt
        )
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
        usedDictionaryHintPrompt: Bool,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    ) {
        guard isCurrentRequest(requestID) else { return }
        transcriptionTask = nil
        isTranscribing = false
        restoreDictionaryHintPromptIfNeeded(
            requestID: requestID,
            usedDictionaryHintPrompt: usedDictionaryHintPrompt
        )
        lastResultWasLikelyNoSpeech = false
        completion(nil)
    }
}
