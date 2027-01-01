import Foundation

public enum StyleRewriteDictationModel: String, CaseIterable, Identifiable, Codable, Sendable {
    case whisper
    case parakeet

    public var id: String { rawValue }
}

public enum StyleRewriteStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case none
    case casual
    case polished
    case chill

    public var id: String { rawValue }

    public var styleIdentifier: String {
        rawValue
    }

    public var displayName: String {
        switch self {
        case .none: return NSLocalizedString("None", bundle: .module, comment: "Name of the Vibes option that leaves dictated text unchanged. Shown on the keyboard's Vibes button and in the Vibes picker.")
        case .polished: return "Polished"
        case .casual: return "Casual"
        case .chill: return "Chill"
        }
    }

    public var description: String {
        switch self {
        case .none:
            return NSLocalizedString("Use the normal post-processed dictation text without KeyVox Vibes.", bundle: .module, comment: "Description of the None Vibes option. KeyVox Vibes is a brand name and stays in English.")
        case .polished:
            return NSLocalizedString("Rewrite dictated text while preserving the original intent and structure.", bundle: .module, comment: "Description of the Polished vibe.")
        case .casual:
            return NSLocalizedString("Remove filler words, format text, and preserve the original tone.", bundle: .module, comment: "Description of the Casual vibe.")
        case .chill:
            return NSLocalizedString("Lowercase with limited punctuation and no filler words for a relaxed vibe.", bundle: .module, comment: "Description of the Chill vibe.")
        }
    }

    /// States which dictation language the rewrite styles support.
    public static var languageSupportNote: String {
        NSLocalizedString("Vibes are currently supported for English only.", bundle: .module, comment: "Note shown with the Vibes styles saying they only rewrite English dictation. Vibes is a brand name and stays in English.")
    }

    public var exampleText: String {
        exampleText(for: .whisper)
    }

    public func exampleText(for dictationModel: StyleRewriteDictationModel) -> String {
        switch dictationModel {
        case .whisper:
            return whisperExampleText
        case .parakeet:
            return parakeetExampleText
        }
    }

    private var whisperExampleText: String {
        switch self {
        case .none:
            return "Hey, um, me and John are gonna be there at 5, no, 530. Can you, uh, can you save us a seat? And, like, I still owe you 10 bucks."
        case .casual:
            return "Hey, me and John are gonna be there at 5:30. Can you save us a seat? And like, I still owe you $10."
        case .polished:
            return "Hey, John and I are going to be there at 5:30. Can you save us a seat? I still owe you $10."
        case .chill:
            return "hey me and john are gonna be there at 530. can you save us a seat? and like i still owe you $10"
        }
    }

    private var parakeetExampleText: String {
        switch self {
        case .none:
            return "Hey, um, me and John are gonna be there at five, no, five thirty. Can you, uh, can you save us a seat? And like, I still owe you ten bucks."
        case .casual:
            return "Hey, me and John are gonna be there at 5:30. Can you save us a seat? And like, I still owe you $10."
        case .polished:
            return "Hey, John and I are going to be there at 5:30. Can you save us a seat? I still owe you $10."
        case .chill:
            return "hey me and john are gonna be there at 530. can you save us a seat? and like i still owe you $10"
        }
    }

    public var usesModelRewrite: Bool {
        switch self {
        case .none:
            return false
        case .polished, .casual, .chill:
            return true
        }
    }

    public func resolvedForModelAvailability(_ isModelAvailable: Bool) -> StyleRewriteStyle {
        if usesModelRewrite && !isModelAvailable {
            return .none
        }

        return self
    }
}

public enum StyleRewriteDictationConfiguration {
    public static let modelContextTokenLimit = 32_768
    public static let modelMaximumGenerationTokenLimit = 8_192
    public static let defaultMaximumResponseTokens = modelMaximumGenerationTokenLimit
    public static let polishedLoRASystemPrompt = "Polish this dictated text. Remove spoken filler and false starts. Convert ain't to standard English. Preserve meaning, structure, and paragraph breaks. Do not drop, duplicate, merge, reorder, or replace paragraph content. Use numerals where appropriate. Output only the result."
    public static let casualLoRASystemPrompt = "Lightly clean this dictated text. Remove clear filler except keep the word like. Preserve slang, profanity, grammar, meaning, lists, and paragraph breaks. Format numbers, dates, money, and percentages when clear. Output only the result."

    public static func request(
        for style: StyleRewriteStyle,
        baseText: String,
        languageCode: String? = nil,
        deterministicVariants: [StyleRewriteInputVariant] = [],
        dictionaryEntries: [String] = [],
        contextTokenLimit: Int = modelContextTokenLimit,
        maximumResponseTokens: Int = defaultMaximumResponseTokens
    ) -> TextTransformRequest? {
        switch style {
        case .none:
            return nil
        case .polished:
            return polishedRequest(
                baseText: baseText,
                languageCode: languageCode,
                deterministicVariants: deterministicVariants,
                dictionaryEntries: dictionaryEntries,
                contextTokenLimit: contextTokenLimit,
                maximumResponseTokens: maximumResponseTokens
            )
        case .casual:
            return casualRequest(
                baseText: baseText,
                languageCode: languageCode,
                deterministicVariants: deterministicVariants,
                dictionaryEntries: dictionaryEntries,
                contextTokenLimit: contextTokenLimit,
                maximumResponseTokens: maximumResponseTokens
            )
        case .chill:
            return chillRequest(
                baseText: baseText,
                languageCode: languageCode,
                deterministicVariants: deterministicVariants,
                dictionaryEntries: dictionaryEntries,
                contextTokenLimit: contextTokenLimit,
                maximumResponseTokens: maximumResponseTokens
            )
        }
    }

    private static func polishedRequest(
        baseText: String,
        languageCode: String?,
        deterministicVariants: [StyleRewriteInputVariant],
        dictionaryEntries: [String],
        contextTokenLimit: Int,
        maximumResponseTokens: Int
    ) -> TextTransformRequest {
        return TextTransformRequest(
            baseText: baseText,
            languageCode: languageCode,
            styleIdentifier: StyleRewriteStyle.polished.styleIdentifier,
            instructions: polishedLoRASystemPrompt,
            promptPrefix: "",
            contextTokenLimit: contextTokenLimit,
            expectedOutputExpansionRatio: 0.75,
            safetyMarginTokens: 384,
            maximumResponseTokens: maximumResponseTokens,
            deterministicVariants: deterministicVariants,
            dictionaryEntries: dictionaryEntries
        )
    }

    private static func casualRequest(
        baseText: String,
        languageCode: String?,
        deterministicVariants: [StyleRewriteInputVariant],
        dictionaryEntries: [String],
        contextTokenLimit: Int,
        maximumResponseTokens: Int
    ) -> TextTransformRequest {
        return TextTransformRequest(
            baseText: baseText,
            languageCode: languageCode,
            styleIdentifier: StyleRewriteStyle.casual.styleIdentifier,
            instructions: casualLoRASystemPrompt,
            promptPrefix: "",
            contextTokenLimit: contextTokenLimit,
            expectedOutputExpansionRatio: 0.75,
            safetyMarginTokens: 384,
            maximumResponseTokens: maximumResponseTokens,
            deterministicVariants: deterministicVariants,
            dictionaryEntries: dictionaryEntries
        )
    }

    private static func chillRequest(
        baseText: String,
        languageCode: String?,
        deterministicVariants: [StyleRewriteInputVariant],
        dictionaryEntries: [String],
        contextTokenLimit: Int,
        maximumResponseTokens: Int
    ) -> TextTransformRequest {
        let cleanupRequest = casualRequest(
            baseText: baseText,
            languageCode: languageCode,
            deterministicVariants: deterministicVariants,
            dictionaryEntries: dictionaryEntries,
            contextTokenLimit: contextTokenLimit,
            maximumResponseTokens: maximumResponseTokens
        )

        return TextTransformRequest(
            baseText: baseText,
            languageCode: languageCode,
            styleIdentifier: StyleRewriteStyle.chill.styleIdentifier,
            instructions: cleanupRequest.instructions,
            promptPrefix: cleanupRequest.promptPrefix,
            promptSuffix: cleanupRequest.promptSuffix,
            contextTokenLimit: cleanupRequest.contextTokenLimit,
            expectedOutputExpansionRatio: cleanupRequest.expectedOutputExpansionRatio,
            safetyMarginTokens: cleanupRequest.safetyMarginTokens,
            maximumResponseTokens: cleanupRequest.maximumResponseTokens,
            deterministicVariants: cleanupRequest.deterministicVariants,
            dictionaryEntries: cleanupRequest.dictionaryEntries
        )
    }
}
