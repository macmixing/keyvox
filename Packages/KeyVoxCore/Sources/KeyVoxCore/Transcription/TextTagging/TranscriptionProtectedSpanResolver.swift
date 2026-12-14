import Foundation

/// The text the dictation tagger may read as context but never edit. Dictionary, email, website,
/// spoken-command and ellipsis ranges come from read-only queries on the owner that rewrites that
/// text later in post-processing, so their detection lives in one place. The token check here adds
/// numeric, code, handle, abbreviation, file-name and stylized tokens.
struct TranscriptionProtectedSpanResolver {
    private static let tokenRegex = try? NSRegularExpression(pattern: #"\S+"#)
    private static let enclosingPunctuation = CharacterSet(charactersIn: "\"'“”‘’()[]{}.,;:!?…")
    private static let sentenceMarks = CharacterSet(charactersIn: ".?!")
    private static let codeSymbols = CharacterSet(charactersIn: "_/\\=<>{}[]|`~^*#$%&+@")

    private let terminalPunctuationNormalizer = TerminalPunctuationNormalizer()
    private let colonNormalizer = ColonNormalizer()
    private let capitalizationNormalizer = SentenceCapitalizationNormalizer()
    private let stylizedCapitalizationPreserver = StylizedCapitalizationPreserver()

    /// UTF-16 ranges in `text`. Call inside the post-processor's linguistic context, after the
    /// dictionary matcher holds the current entries.
    func lockedRanges(
        in text: String,
        dictionaryMatcher: DictionaryMatcher,
        dictionaryEntries: [DictionaryEntry]
    ) -> [NSRange] {
        guard !text.isEmpty else { return [] }
        let ranges = dictionaryMatcher.matchedRanges(in: text)
            + EmailAddressNormalizer.matchedRanges(in: text)
            + WebsiteNormalizer.matchedRanges(in: text)
            + terminalPunctuationNormalizer.spokenCommandRanges(in: text)
            + colonNormalizer.spokenCommandRanges(in: text, dictionaryEntries: dictionaryEntries)
            + EllipsisContinuationNormalizer.continuationRanges(in: text)
            + ModelEllipsisArtifactNormalizer.artifactRanges(in: text)
            + EmailAddressNormalizer.spacedEllipsisRanges(in: text)
            + protectedTokenRanges(in: text)
        return ranges.filter { $0.location != NSNotFound && $0.length > 0 }
    }

    /// Whitespace-delimited tokens, without enclosing punctuation, whose spelling another owner
    /// keeps: stylized capitals, file names, numbers, code and handles, and dotted forms such as
    /// abbreviations and versions.
    private func protectedTokenRanges(in text: String) -> [NSRange] {
        guard let regex = Self.tokenRegex else { return [] }
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        return regex.matches(in: text, options: [], range: fullRange).compactMap { match in
            let core = coreRange(of: match.range, in: nsText)
            guard core.length > 0 else { return nil }
            let token = nsText.substring(with: core)
            return isProtected(token, at: core, in: text) ? core : nil
        }
    }

    private func coreRange(of range: NSRange, in text: NSString) -> NSRange {
        var start = range.location
        var end = NSMaxRange(range)
        while start < end, isEnclosingPunctuation(text.character(at: start)) { start += 1 }
        while end > start, isEnclosingPunctuation(text.character(at: end - 1)) { end -= 1 }
        return NSRange(start..<end)
    }

    private func isEnclosingPunctuation(_ unit: unichar) -> Bool {
        UnicodeScalar(unit).map(Self.enclosingPunctuation.contains) ?? false
    }

    private func isProtected(_ token: String, at range: NSRange, in text: String) -> Bool {
        let scalars = token.unicodeScalars
        if stylizedCapitalizationPreserver.preservesExistingCasing(in: token) { return true }
        if scalars.contains(where: CharacterSet.decimalDigits.contains) { return true }
        if scalars.contains(where: Self.codeSymbols.contains) { return true }
        let utf16 = Array(token.utf16)
        for offset in utf16.indices where offset + 1 < utf16.count {
            guard let scalar = UnicodeScalar(utf16[offset]), Self.sentenceMarks.contains(scalar) else { continue }
            if capitalizationNormalizer.isLikelyFilenameExtensionBoundary(text, dotLocation: range.location + offset) {
                return true
            }
            // A mark inside the token joins its parts, as in an abbreviation or version.
            if let next = UnicodeScalar(utf16[offset + 1]), CharacterSet.alphanumerics.contains(next) {
                return true
            }
        }
        return false
    }
}
