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
    private let joinedWordCasing: DictationJoinedWordCasing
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
    private let protectedSpanResolver = TranscriptionProtectedSpanResolver()
    private let textTaggerLoading = DispatchGroup()
    /// Written once by the loading work before `textTaggerLoading` leaves; read only after it.
    private var loadedTextTagger: any DictationTextTagging = NoOpDictationTextTagger()
    private var dictionaryFingerprint = ""

    // Keep teardown explicit to avoid synthesized deinit runtime issues in test host.
    deinit {}

    public convenience init() {
        self.init(linguisticAnalyzer: TextLinguistics.provider)
    }

    /// `textTagger` runs once on a background queue so a host can load model files without
    /// holding up the main thread or dictionary updates. The first tagging waits for it.
    public init(
        linguisticAnalyzer: any LinguisticAnalyzing,
        textTagger: @escaping @Sendable () -> any DictationTextTagging = { NoOpDictationTextTagger() }
    ) {
        self.linguisticAnalyzer = linguisticAnalyzer
        joinedWordCasing = DictationJoinedWordCasing(linguisticAnalyzer: linguisticAnalyzer)
        DispatchQueue.global(qos: .userInitiated).async(group: textTaggerLoading) {
            self.loadedTextTagger = textTagger()
        }
    }

    private var textTagger: any DictationTextTagging {
        textTaggerLoading.wait()
        return loadedTextTagger
    }

    public func updateDictionaryEntries(_ entries: [DictionaryEntry]) {
        processingQueue.sync {
            TextLinguistics.$provider.withValue(linguisticAnalyzer) {
                updateDictionaryEntriesSynchronously(entries)
            }
        }
    }

    private func updateDictionaryEntriesSynchronously(_ entries: [DictionaryEntry]) {
        let fingerprint = fingerprint(for: entries)
        guard fingerprint != dictionaryFingerprint else { return }
        dictionaryFingerprint = fingerprint
        dictionaryMatcher.rebuildIndex(entries: entries)
    }

    /// `localeContext` defaults to the language in `languageCode`. Callers that already tagged
    /// the text with `tagTextsAsync` pass `skipTextTagging` so it is tagged only once.
    public func process(
        _ text: String,
        dictionaryEntries: [DictionaryEntry],
        renderMode: ListRenderMode,
        listFormattingEnabled: Bool = true,
        forceAllCaps: Bool = false,
        languageCode: String? = nil,
        localeContext: DictationLocaleContext? = nil,
        skipTextTagging: Bool = false
    ) -> String {
        let debugLoggingEnabled = currentDebugLoggingEnabled
        return processingQueue.sync {
            processOnQueue(
                text,
                dictionaryEntries: dictionaryEntries,
                renderMode: renderMode,
                listFormattingEnabled: listFormattingEnabled,
                forceAllCaps: forceAllCaps,
                languageCode: languageCode,
                textTaggingLocale: skipTextTagging
                    ? nil
                    : localeContext ?? DictationLocaleContext(asrLanguageCode: languageCode),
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
        languageCode: String? = nil,
        localeContext: DictationLocaleContext? = nil,
        skipTextTagging: Bool = false
    ) async -> String {
        let debugLoggingEnabled = currentDebugLoggingEnabled
        let textTaggingLocale = skipTextTagging
            ? nil
            : localeContext ?? DictationLocaleContext(asrLanguageCode: languageCode)
        return await withCheckedContinuation { continuation in
            processingQueue.async {
                let output = self.processOnQueue(
                    text,
                    dictionaryEntries: dictionaryEntries,
                    renderMode: renderMode,
                    listFormattingEnabled: listFormattingEnabled,
                    forceAllCaps: forceAllCaps,
                    languageCode: languageCode,
                    textTaggingLocale: textTaggingLocale,
                    debugLoggingEnabled: debugLoggingEnabled
                )
                continuation.resume(returning: output)
            }
        }
    }

    /// Tags the inline text once and applies the edits that map safely in both renderings, which
    /// differ only in the separators at silence boundaries. The paragraphs rendering marks where the
    /// engine's chunks were joined, and the tagger only joins sentences there.
    public func tagTextsAsync(
        inlineText: String,
        paragraphsText: String,
        dictionaryEntries: [DictionaryEntry],
        localeContext: DictationLocaleContext,
        engine: DictationTranscriptionEngine? = nil,
        chunkJoinRedecodeTexts: [String?] = []
    ) async -> (inlineText: String, paragraphsText: String) {
        await onProcessingQueue(localeContext) {
            self.tagSynchronously(
                inlineText: inlineText,
                paragraphsText: paragraphsText,
                dictionaryEntries: dictionaryEntries,
                localeContext: localeContext,
                engine: engine,
                chunkJoinRedecodeTexts: chunkJoinRedecodeTexts
            )
        }
    }

    /// The tagger inputs and edits the tagging step of `tagTextsAsync` would apply, so an offline
    /// replay measures exactly what dictation does. Nil when no tagger is loaded or the text is empty.
    public func textTagProposalAsync(
        inlineText: String,
        paragraphsText: String,
        dictionaryEntries: [DictionaryEntry],
        localeContext: DictationLocaleContext,
        engine: DictationTranscriptionEngine?,
        chunkJoinRedecodeTexts: [String?] = []
    ) async -> (inline: DictationTextTaggerInput, paragraphs: DictationTextTaggerInput, edits: [DictationTextTagEdit])? {
        await onProcessingQueue(localeContext) {
            guard let proposal = self.proposeSynchronously(
                inlineText: inlineText,
                paragraphsText: paragraphsText,
                dictionaryEntries: dictionaryEntries,
                localeContext: localeContext,
                engine: engine,
                chunkJoinRedecodeTexts: chunkJoinRedecodeTexts
            ) else { return nil }
            let paragraphs = self.paragraphsInput(
                paragraphsText,
                inline: proposal.inline,
                dictionaryEntries: dictionaryEntries,
                localeContext: localeContext,
                engine: engine
            )
            return (proposal.inline, paragraphs, proposal.edits)
        }
    }

    private func onProcessingQueue<T>(
        _ localeContext: DictationLocaleContext,
        _ work: @escaping () -> T
    ) async -> T {
        let debugLoggingEnabled = currentDebugLoggingEnabled
        return await withCheckedContinuation { continuation in
            processingQueue.async {
                let output = TextLinguistics.$processingLanguageCode.withValue(localeContext.asrLanguageCode) {
                    TextLinguistics.$provider.withValue(self.linguisticAnalyzer) {
                        self.withDebugLogging(debugLoggingEnabled) { work() }
                    }
                }
                continuation.resume(returning: output)
            }
        }
    }

    private func tagSynchronously(
        inlineText: String,
        paragraphsText: String,
        dictionaryEntries: [DictionaryEntry],
        localeContext: DictationLocaleContext,
        engine: DictationTranscriptionEngine?,
        chunkJoinRedecodeTexts: [String?]
    ) -> (inlineText: String, paragraphsText: String) {
        guard let proposal = proposeSynchronously(
            inlineText: inlineText,
            paragraphsText: paragraphsText,
            dictionaryEntries: dictionaryEntries,
            localeContext: localeContext,
            engine: engine,
            chunkJoinRedecodeTexts: chunkJoinRedecodeTexts
        ), !proposal.edits.isEmpty else { return (inlineText, paragraphsText) }
        let paragraphs = paragraphsInput(
            paragraphsText,
            inline: proposal.inline,
            dictionaryEntries: dictionaryEntries,
            localeContext: localeContext,
            engine: engine
        )
        let output = DictationTextTagEditApplier.apply(
            proposal.edits,
            inline: proposal.inline,
            paragraphs: paragraphs,
            includesApostrophe: textTagger.includesApostrophe
        )
        #if DEBUG
        logPipelineStage("textTagged", output.inlineText)
        #endif
        return output
    }

    private func proposeSynchronously(
        inlineText: String,
        paragraphsText: String,
        dictionaryEntries: [DictionaryEntry],
        localeContext: DictationLocaleContext,
        engine: DictationTranscriptionEngine?,
        chunkJoinRedecodeTexts: [String?]
    ) -> (inline: DictationTextTaggerInput, edits: [DictationTextTagEdit])? {
        guard !(textTagger is NoOpDictationTextTagger), !inlineText.isEmpty else { return nil }
        updateDictionaryEntriesSynchronously(dictionaryEntries)
        let joins = DictationChunkJoins.wordIndices(
            inParagraphs: paragraphsText,
            includesApostrophe: textTagger.includesApostrophe
        )
        let inline = taggerInput(
            inlineText,
            dictionaryEntries: dictionaryEntries,
            localeContext: localeContext,
            engine: engine,
            chunkJoinWordIndices: joins,
            chunkJoinRedecodes: DictationSeamRedecodeVerdict.verdicts(
                paragraphsText: paragraphsText,
                chunkJoinWordIndices: joins,
                redecodeTexts: chunkJoinRedecodeTexts,
                includesApostrophe: textTagger.includesApostrophe
            )
        )
        let edits = joinedWordCasing.completing(
            textTagger.tag(inline),
            in: inline,
            includesApostrophe: textTagger.includesApostrophe
        )
        #if DEBUG
        if TranscriptionPostProcessingDebugLogging.isEnabled {
            print("[KVXPost] textTagEdits proposed=\(edits.count) lockedRanges=\(inline.lockedRanges.count)")
        }
        #endif
        return (inline, edits)
    }

    private func paragraphsInput(
        _ paragraphsText: String,
        inline: DictationTextTaggerInput,
        dictionaryEntries: [DictionaryEntry],
        localeContext: DictationLocaleContext,
        engine: DictationTranscriptionEngine?
    ) -> DictationTextTaggerInput {
        paragraphsText == inline.text
            ? inline
            : taggerInput(
                paragraphsText,
                dictionaryEntries: dictionaryEntries,
                localeContext: localeContext,
                engine: engine,
                chunkJoinWordIndices: inline.chunkJoinWordIndices,
                chunkJoinRedecodes: inline.chunkJoinRedecodes
            )
    }

    private func taggerInput(
        _ text: String,
        dictionaryEntries: [DictionaryEntry],
        localeContext: DictationLocaleContext,
        engine: DictationTranscriptionEngine?,
        chunkJoinWordIndices: IndexSet,
        chunkJoinRedecodes: [Int: Bool]
    ) -> DictationTextTaggerInput {
        DictationTextTaggerInput(
            text: text,
            localeContext: localeContext,
            lockedRanges: protectedSpanResolver.lockedRanges(
                in: text,
                dictionaryMatcher: dictionaryMatcher,
                dictionaryEntries: dictionaryEntries
            ),
            engine: engine,
            chunkJoinWordIndices: chunkJoinWordIndices,
            chunkJoinRedecodes: chunkJoinRedecodes
        )
    }

    private func processOnQueue(
        _ text: String,
        dictionaryEntries: [DictionaryEntry],
        renderMode: ListRenderMode,
        listFormattingEnabled: Bool,
        forceAllCaps: Bool,
        languageCode: String?,
        textTaggingLocale: DictationLocaleContext?,
        debugLoggingEnabled: Bool
    ) -> String {
        TextLinguistics.$processingLanguageCode.withValue(languageCode) {
            TextLinguistics.$provider.withValue(linguisticAnalyzer) {
                withDebugLogging(debugLoggingEnabled) {
                    processSynchronously(
                        text,
                        dictionaryEntries: dictionaryEntries,
                        renderMode: renderMode,
                        listFormattingEnabled: listFormattingEnabled,
                        forceAllCaps: forceAllCaps,
                        languageCode: languageCode,
                        textTaggingLocale: textTaggingLocale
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
        dictionaryEntries: [DictionaryEntry],
        renderMode: ListRenderMode,
        listFormattingEnabled: Bool = true,
        forceAllCaps: Bool = false,
        languageCode: String? = nil,
        textTaggingLocale: DictationLocaleContext?
    ) -> String {
        guard !text.isEmpty else { return "" }

        #if DEBUG
        logPipelineStage("input", text)
        if TranscriptionPostProcessingDebugLogging.isEnabled {
            print(
                "[KVXPost] settings listFormattingEnabled=\(listFormattingEnabled) " +
                "renderMode=\(renderMode) dictionaryEntries=\(dictionaryEntries.count)"
            )
        }
        #endif

        updateDictionaryEntriesSynchronously(dictionaryEntries)
        let taggedText = textTaggingLocale.map {
            tagSynchronously(
                inlineText: text,
                paragraphsText: text,
                dictionaryEntries: dictionaryEntries,
                localeContext: $0,
                engine: nil,
                chunkJoinRedecodeTexts: []
            ).inlineText
        } ?? text
        let emailNormalizedInput = EmailAddressNormalizer.normalize(in: taggedText)
        #if DEBUG
        logPipelineStage("emailNormalizedInput", emailNormalizedInput)
        #endif

        let matchResult = dictionaryMatcher.apply(to: emailNormalizedInput)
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
        let listFormatted = listFormattingEnabled
            ? listFormattingEngine.formatIfNeeded(mathNormalized, renderMode: renderMode, languageCode: languageCode)
            : mathNormalized
        #if DEBUG
        logPipelineStage("listFormatted", listFormatted)
        #endif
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
        let whitespaceNormalized = whitespaceNormalizer.normalize(groupedNumericOutput, renderMode: renderMode)
        #if DEBUG
        logPipelineStage("whitespaceNormalized", whitespaceNormalized)
        #endif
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
        let output = allCapsOverrideNormalizer.normalize(in: modelEllipsisArtifactsRemoved, isEnabled: forceAllCaps)
        #if DEBUG
        if forceAllCaps {
            logPipelineStage("allCapsOverride", output)
        }
        logPipelineStage("output", output)
        #endif
        return output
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
