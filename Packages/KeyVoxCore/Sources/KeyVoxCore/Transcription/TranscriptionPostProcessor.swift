import Foundation
import KeyVoxLinguistics

#if DEBUG
enum TranscriptionPostProcessingDebugLogging {
    @TaskLocal static var isEnabled = !isRunningUnderTests

    private static var isRunningUnderTests: Bool {
        let environment = ProcessInfo.processInfo.environment
        if environment["XCTestConfigurationFilePath"] != nil {
            return true
        }

        return NSClassFromString("XCTestCase") != nil
            || NSClassFromString("XCTest.XCTestCase") != nil
    }
}
#endif

public final class TranscriptionPostProcessor: @unchecked Sendable {
    private let linguisticAnalyzer: any LinguisticAnalyzing
    private let processingQueue = DispatchQueue(
        label: "com.cueit.keyvox.transcription-post-processing",
        qos: .userInitiated
    )
    private let dictionaryMatcher = DictionaryMatcher()
    private let listFormattingEngine = ListFormattingEngine()
    private let laughterNormalizer = LaughterNormalizer()
    private let characterSpamNormalizer = CharacterSpamNormalizer()
    private let asteriskCensorshipArtifactNormalizer = AsteriskCensorshipArtifactNormalizer()
    private let timeExpressionNormalizer = TimeExpressionNormalizer()
    private let dateNormalizer = DateNormalizer()
    private let mathExpressionNormalizer = MathExpressionNormalizer()
    private let thousandsGroupingNormalizer = ThousandsGroupingNormalizer()
    private let colonNormalizer = ColonNormalizer()
    private let allCapsOverrideNormalizer = AllCapsOverrideNormalizer()
    private let whitespaceNormalizer = WhitespaceNormalizer()
    private let capitalizationNormalizer = SentenceCapitalizationNormalizer()
    private let ellipsisContinuationNormalizer = EllipsisContinuationNormalizer()
    private let modelEllipsisArtifactNormalizer = ModelEllipsisArtifactNormalizer()
    private let terminalPunctuationNormalizer = TerminalPunctuationNormalizer()
    private let terminalPeriodNormalizer = TerminalPeriodNormalizer()
    private var dictionaryFingerprint = ""
    /// Comparing the entries themselves is much faster than their fingerprint, mostly only a look.
    private var indexedEntries: [DictionaryEntry] = []

    // Keep teardown explicit to avoid synthesized deinit runtime issues in test host.
    deinit {}

    public convenience init() {
        self.init(linguisticAnalyzer: TextLinguistics.provider)
    }

    public init(linguisticAnalyzer: any LinguisticAnalyzing) {
        self.linguisticAnalyzer = linguisticAnalyzer
    }

    public func updateDictionaryEntries(_ entries: [DictionaryEntry]) {
        processingQueue.sync {
            TextLinguistics.$provider.withValue(linguisticAnalyzer) {
                updateDictionaryEntriesSynchronously(entries)
            }
        }
    }

    private func updateDictionaryEntriesSynchronously(_ entries: [DictionaryEntry]) {
        guard entries != indexedEntries else { return }
        indexedEntries = entries
        let fingerprint = fingerprint(for: entries)
        guard fingerprint != dictionaryFingerprint else { return }
        dictionaryFingerprint = fingerprint
        dictionaryMatcher.rebuildIndex(entries: entries)
    }

    public func process(
        _ text: String,
        dictionaryEntries: [DictionaryEntry],
        renderMode: ListRenderMode,
        listFormattingEnabled: Bool = true,
        forceAllCaps: Bool = false,
        languageCode: String? = nil
    ) -> String {
        let debugLoggingEnabled = currentDebugLoggingEnabled
        let context = TranscriptionCleanupContext(dictionaryEntries: dictionaryEntries, languageCode: languageCode)
        return processingQueue.sync {
            processOnQueue(
                text,
                renderMode: renderMode,
                listFormattingEnabled: listFormattingEnabled,
                forceAllCaps: forceAllCaps,
                context: context,
                debugLoggingEnabled: debugLoggingEnabled
            )
        }
    }

    public func processAsync(
        _ text: String,
        dictionaryEntries: [DictionaryEntry],
        renderMode: ListRenderMode,
        listFormattingEnabled: Bool = true,
        forceAllCaps: Bool = false,
        languageCode: String? = nil
    ) async -> String {
        await processAsync(
            text,
            renderMode: renderMode,
            listFormattingEnabled: listFormattingEnabled,
            forceAllCaps: forceAllCaps,
            context: TranscriptionCleanupContext(dictionaryEntries: dictionaryEntries, languageCode: languageCode)
        )
    }

    /// Runs of the same dictation share a context, which keeps them from repeating each other's work.
    func processAsync(
        _ text: String,
        renderMode: ListRenderMode,
        listFormattingEnabled: Bool,
        forceAllCaps: Bool = false,
        context: TranscriptionCleanupContext
    ) async -> String {
        let debugLoggingEnabled = currentDebugLoggingEnabled
        return await withCheckedContinuation { continuation in
            processingQueue.async {
                let output = self.processOnQueue(
                    text,
                    renderMode: renderMode,
                    listFormattingEnabled: listFormattingEnabled,
                    forceAllCaps: forceAllCaps,
                    context: context,
                    debugLoggingEnabled: debugLoggingEnabled
                )
                continuation.resume(returning: output)
            }
        }
    }

    /// Runs `work` on the matcher under the same conditions as a cleanup in that language.
    func withDictionaryMatcher<Output: Sendable>(
        entries: [DictionaryEntry],
        languageCode: String?,
        _ work: @escaping @Sendable (DictionaryMatcher) -> Output
    ) async -> Output {
        await withCheckedContinuation { continuation in
            processingQueue.async {
                let output = TextLinguistics.$processingLanguageCode.withValue(languageCode) {
                    TextLinguistics.$provider.withValue(self.linguisticAnalyzer) {
                        self.updateDictionaryEntriesSynchronously(entries)
                        return work(self.dictionaryMatcher)
                    }
                }
                continuation.resume(returning: output)
            }
        }
    }

    private func processOnQueue(
        _ text: String,
        renderMode: ListRenderMode,
        listFormattingEnabled: Bool,
        forceAllCaps: Bool,
        context: TranscriptionCleanupContext,
        debugLoggingEnabled: Bool
    ) -> String {
        TextLinguistics.$processingLanguageCode.withValue(context.languageCode) {
            TextLinguistics.$provider.withValue(linguisticAnalyzer) {
                withDebugLogging(debugLoggingEnabled) {
                    processSynchronously(
                        text,
                        renderMode: renderMode,
                        listFormattingEnabled: listFormattingEnabled,
                        forceAllCaps: forceAllCaps,
                        context: context
                    )
                }
            }
        }
    }

    private var currentDebugLoggingEnabled: Bool {
#if DEBUG
        TranscriptionPostProcessingDebugLogging.isEnabled
#else
        true
#endif
    }

    private func withDebugLogging<T>(
        _ enabled: Bool,
        operation: () -> T
    ) -> T {
#if DEBUG
        TranscriptionPostProcessingDebugLogging.$isEnabled.withValue(enabled, operation: operation)
#else
        operation()
#endif
    }

    private func processSynchronously(
        _ text: String,
        renderMode: ListRenderMode,
        listFormattingEnabled: Bool,
        forceAllCaps: Bool,
        context: TranscriptionCleanupContext
    ) -> String {
        guard !text.isEmpty else { return "" }

        #if DEBUG
        logPipelineStage("input", text)
        if TranscriptionPostProcessingDebugLogging.isEnabled {
            print(
                "[KVXPost] settings listFormattingEnabled=\(listFormattingEnabled) " +
                "renderMode=\(renderMode) dictionaryEntries=\(context.dictionaryEntries.count)"
            )
        }
        #endif

        let mathNormalized = context.output(of: .beforeLists, for: text) {
            normalizeBeforeLists($0, context: context)
        }
        let listFormatted = listFormattingEnabled
            ? context.output(of: .lists(renderMode), for: mathNormalized) {
                listFormattingEngine.formatIfNeeded($0, renderMode: renderMode, languageCode: context.languageCode)
            }
            : mathNormalized
        #if DEBUG
        logPipelineStage("listFormatted", listFormatted)
        #endif
        let groupedNumericOutput = context.output(of: .afterLists, for: listFormatted, run: normalizeAfterLists)
        let whitespaceNormalized = whitespaceNormalizer.normalize(groupedNumericOutput, renderMode: renderMode)
        #if DEBUG
        logPipelineStage("whitespaceNormalized", whitespaceNormalized)
        #endif
        let finished = context.output(of: .finishing, for: whitespaceNormalized) {
            finish($0, dictionaryEntries: context.dictionaryEntries, languageCode: context.languageCode)
        }
        let output = allCapsOverrideNormalizer.normalize(in: finished, isEnabled: forceAllCaps)
        #if DEBUG
        if forceAllCaps {
            logPipelineStage("allCapsOverride", output)
        }
        logPipelineStage("output", output)
        #endif
        return output
    }

    private func normalizeBeforeLists(_ text: String, context: TranscriptionCleanupContext) -> String {
        let dictionaryEntries = context.dictionaryEntries
        updateDictionaryEntriesSynchronously(dictionaryEntries)
        let emailNormalizedInput = EmailAddressNormalizer.normalize(in: text)
        #if DEBUG
        logPipelineStage("emailNormalizedInput", emailNormalizedInput)
        #endif

        let matchResult = dictionaryMatcher.apply(to: emailNormalizedInput, findings: context.dictionaryFindings)
        #if DEBUG
        if TranscriptionPostProcessingDebugLogging.isEnabled, matchResult.stats.attempted > 0 {
            print(
                "[DictionaryMatcher] attempts=\(matchResult.stats.attempted) accepted=\(matchResult.stats.accepted) " +
                "lowScore=\(matchResult.stats.rejectedLowScore) ambiguity=\(matchResult.stats.rejectedAmbiguity) " +
                "commonWord=\(matchResult.stats.rejectedCommonWord) short=\(matchResult.stats.rejectedShortToken) " +
                "overlap=\(matchResult.stats.rejectedOverlap)"
            )
        }
        logPipelineStage("dictionaryNormalized", matchResult.text)
        #endif
        let normalized = matchResult.text

        let idiomNormalized = normalizeIdioms(in: normalized)
        #if DEBUG
        logPipelineStage("idiomNormalized", idiomNormalized)
        #endif
        let colonNormalized = colonNormalizer.normalize(in: idiomNormalized, dictionaryEntries: dictionaryEntries)
        #if DEBUG
        logPipelineStage("colonNormalized", colonNormalized)
        #endif
        let spokenQuantityNormalized = thousandsGroupingNormalizer.normalizeSpokenQuantities(in: colonNormalized)
        #if DEBUG
        logPipelineStage("spokenQuantityNormalized", spokenQuantityNormalized)
        #endif
        let mathNormalized = mathExpressionNormalizer.normalize(in: spokenQuantityNormalized)
        #if DEBUG
        logPipelineStage("mathNormalized", mathNormalized)
        #endif
        return mathNormalized
    }

    private func normalizeAfterLists(_ listFormatted: String) -> String {
        let laughterNormalized = laughterNormalizer.normalize(in: listFormatted)
        #if DEBUG
        logPipelineStage("laughterNormalized", laughterNormalized)
        #endif
        let characterSpamNormalized = characterSpamNormalizer.normalize(in: laughterNormalized)
        #if DEBUG
        logPipelineStage("characterSpamNormalized", characterSpamNormalized)
        #endif
        let asteriskCensorshipNormalized = asteriskCensorshipArtifactNormalizer.normalize(in: characterSpamNormalized)
        #if DEBUG
        logPipelineStage("asteriskCensorshipNormalized", asteriskCensorshipNormalized)
        #endif
        let timeNormalized = normalizeTimeExpressions(in: asteriskCensorshipNormalized)
        #if DEBUG
        logPipelineStage("timeNormalized", timeNormalized)
        #endif
        let dateNormalized = normalizeDates(in: timeNormalized)
        #if DEBUG
        logPipelineStage("dateNormalized", dateNormalized)
        #endif
        let emailNormalizedOutput = EmailAddressNormalizer.normalize(in: dateNormalized)
        #if DEBUG
        logPipelineStage("emailNormalizedOutput", emailNormalizedOutput)
        #endif
        let websiteNormalizedOutput = WebsiteNormalizer.normalizeDomainCasing(in: emailNormalizedOutput)
        #if DEBUG
        logPipelineStage("websiteNormalizedOutput", websiteNormalizedOutput)
        #endif
        let groupedNumericOutput = thousandsGroupingNormalizer.normalize(in: websiteNormalizedOutput)
        #if DEBUG
        logPipelineStage("groupedNumericOutput", groupedNumericOutput)
        #endif
        return groupedNumericOutput
    }

    private func finish(
        _ whitespaceNormalized: String,
        dictionaryEntries: [DictionaryEntry],
        languageCode: String?
    ) -> String {
        let endsWithSpokenPause = terminalPunctuationNormalizer.endsWithSpokenPauseCommand(whitespaceNormalized)
        let spokenTerminalPunctuationNormalized = terminalPunctuationNormalizer.normalizeSpokenTerminalPunctuation(
            in: whitespaceNormalized,
            dictionaryEntries: dictionaryEntries
        )
        #if DEBUG
        logPipelineStage("spokenTerminalPunctuationNormalized", spokenTerminalPunctuationNormalized)
        #endif
        let sentenceNormalized = capitalizationNormalizer.normalizeSentenceStarts(
            in: spokenTerminalPunctuationNormalized
        )
        #if DEBUG
        logPipelineStage("sentenceNormalized", sentenceNormalized)
        #endif
        let ellipsisContinuationNormalized = ellipsisContinuationNormalizer.normalize(
            in: sentenceNormalized,
            dictionaryEntries: dictionaryEntries
        )
        #if DEBUG
        logPipelineStage("ellipsisContinuationNormalized", ellipsisContinuationNormalized)
        #endif
        let punctuatedOutput = terminalPunctuationNormalizer.appendTerminalPeriodIfEndingInFormattedTime(
            ellipsisContinuationNormalized
        )
        let terminalPeriodNormalized = terminalPeriodNormalizer.appendTerminalPeriodIfNeeded(
            to: punctuatedOutput,
            languageCode: languageCode,
            keepsSpokenTerminalPunctuation: endsWithSpokenPause
        )
        let modelEllipsisArtifactsRemoved = modelEllipsisArtifactNormalizer.removeArtifacts(
            from: terminalPeriodNormalized
        )
        #if DEBUG
        logPipelineStage("modelEllipsisArtifactsRemoved", modelEllipsisArtifactsRemoved)
        #endif
        return modelEllipsisArtifactsRemoved
    }

    private func fingerprint(for entries: [DictionaryEntry]) -> String {
        entries
            .map { "\($0.id.uuidString):\($0.phrase)" }
            .sorted()
            .joined(separator: "|")
    }

    private func normalizeIdioms(in text: String) -> String {
        replacingMatches(pattern: #"\bhole\s+in\s+one\b"#, in: text) { _, _ in
            "hole-in-one"
        }
    }

    private func normalizeTimeExpressions(in text: String) -> String {
        timeExpressionNormalizer.normalize(in: text)
    }

    private func normalizeDates(in text: String) -> String {
        dateNormalizer.normalize(in: text)
    }

    private func replacingMatches(
        pattern: String,
        in text: String,
        transform: (_ match: NSTextCheckingResult, _ nsText: NSString) -> String?
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return text
        }

        let nsText = text as NSString
        let mutable = NSMutableString(string: text)
        let fullRange = NSRange(location: 0, length: nsText.length)
        let matches = regex.matches(in: text, options: [], range: fullRange)
        for match in matches.reversed() {
            guard let replacement = transform(match, nsText) else { continue }
            mutable.replaceCharacters(in: match.range, with: replacement)
        }

        return mutable as String
    }

    #if DEBUG
    private static let debugEmailLikeRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: "[A-Z0-9._%+\\-]+@[A-Z0-9.\\-]+\\.[A-Z]{2,}",
        options: [.caseInsensitive]
    )

    private func logPipelineStage(_ stage: String, _ value: String) {
        guard TranscriptionPostProcessingDebugLogging.isEnabled else { return }
        let summary = debugTextSummary(value)
        if rawDebugTextLoggingEnabled {
            let escaped = truncatedDebugEscaped(value, maxCharacters: 400)
            print("[KVXPost] \(stage) \(summary) text=\(escaped)")
        } else {
            print("[KVXPost] \(stage) \(summary)")
        }
    }

    private var rawDebugTextLoggingEnabled: Bool {
        ProcessInfo.processInfo.environment["KVX_DEBUG_LOG_RAW_TEXT"] == "1"
    }

    private func debugTextSummary(_ text: String) -> String {
        let chars = text.count
        let words = text.split(whereSeparator: \.isWhitespace).count
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).count
        let atSigns = text.filter { $0 == "@" }.count
        let emailLikeCount: Int = {
            guard let regex = Self.debugEmailLikeRegex else { return 0 }
            let nsText = text as NSString
            let range = NSRange(location: 0, length: nsText.length)
            return regex.numberOfMatches(in: text, options: [], range: range)
        }()
        return "chars=\(chars) words=\(words) lines=\(lines) at=\(atSigns) emailLike=\(emailLikeCount)"
    }

    private func truncatedDebugEscaped(_ text: String, maxCharacters: Int) -> String {
        let escaped = text.replacingOccurrences(of: "\n", with: "\\n")
        guard escaped.count > maxCharacters else { return escaped }
        let end = escaped.index(escaped.startIndex, offsetBy: maxCharacters)
        return "\(escaped[..<end])..."
    }
    #endif
}
