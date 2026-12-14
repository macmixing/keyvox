import Foundation

public protocol DictationTextTagging: Sendable {
    func tag(_ input: DictationTextTaggerInput) -> [DictationTextTagEdit]
    /// Whether an edge apostrophe belongs to the case-folded word, so edits map to the
    /// same word indices the tagger used.
    func includesApostrophe(_ key: String) -> Bool
}

extension DictationTextTagging {
    public func includesApostrophe(_ key: String) -> Bool { false }
}

public struct DictationLocaleContext: Sendable, Equatable {
    public let asrLanguageCode: String?
    public let configuredLanguageCode: String?
    public let hostRegionIdentifier: String?

    public init(
        asrLanguageCode: String? = nil,
        configuredLanguageCode: String? = nil,
        hostRegionIdentifier: String? = nil
    ) {
        self.asrLanguageCode = asrLanguageCode
        self.configuredLanguageCode = configuredLanguageCode
        self.hostRegionIdentifier = hostRegionIdentifier
    }

    /// The same configured language and region with the language the recognizer reported.
    public func withASRLanguageCode(_ code: String?) -> DictationLocaleContext {
        DictationLocaleContext(
            asrLanguageCode: code,
            configuredLanguageCode: configuredLanguageCode,
            hostRegionIdentifier: hostRegionIdentifier
        )
    }
}

public struct DictationTextTaggerInput: Sendable, Equatable {
    public let text: String
    public let localeContext: DictationLocaleContext
    /// UTF-16 ranges in this exact text. Protected text remains available as context.
    public let lockedRanges: [NSRange]

    public init(text: String, localeContext: DictationLocaleContext, lockedRanges: [NSRange] = []) {
        self.text = text
        self.localeContext = localeContext
        self.lockedRanges = lockedRanges
    }
}

public enum BoundaryReplacement: Sendable, Equatable {
    case space
    case comma
}

public enum DictationWordCasing: Sendable, Equatable {
    case lowercase
    case capitalized
    case allCaps
}

/// All indices refer to the original, zero-based sequence of DictationWordSpan values.
public enum DictationTextTagEdit: Sendable, Equatable {
    /// Replace the terminal mark and separator immediately before this word.
    case replaceBoundary(wordIndex: Int, replacement: BoundaryReplacement)
    case setCasing(wordIndex: Int, casing: DictationWordCasing)
    /// Replace a nonempty range with a complete, already cased word sequence.
    case replaceSpan(wordRange: Range<Int>, replacement: String)
}
