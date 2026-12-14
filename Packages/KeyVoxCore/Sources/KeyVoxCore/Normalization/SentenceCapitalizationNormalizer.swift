import Foundation

public struct SentenceCapitalizationNormalizer {
    private static let domainLikeTokenRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"(?i)^(?:https?://)?(?:www\.)?[a-z0-9\-]+(?:\.[a-z0-9\-]+)+/?$"#,
        options: []
    )
    private static let startOfTextRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"^(\s*["'“”‘’\(\[\{]*)([a-z])"#,
        options: []
    )
    private static let sentenceBoundaryRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"(?<!\d)([.!?:…]["'”’\)\]\}]*)(\s*)([a-z])"#,
        options: []
    )
    private static let lineBreakRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"(\n)([ \t]*["'“”‘’\(\[\{]*)([a-z])"#,
        options: []
    )
    private static let standaloneLowercasePronounRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"(?<![A-Za-z0-9_])i(?![A-Za-z0-9_])"#,
        options: []
    )
    private static let domainLabelCharacterSet = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-"
    )
    private static let filenameComponentCharacterSet = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-"
    )
    private static let sentenceTerminalPunctuation = CharacterSet(charactersIn: ".!?:…")
    private static let sentenceClosingPunctuation = CharacterSet(charactersIn: "\"'“”‘’)]}")
    private let stylizedCapitalizationPreserver = StylizedCapitalizationPreserver()

    public init() {}

    public func normalizeSentenceStarts(in text: String) -> String {
        let textStartNormalized = capitalizeAtTextStart(text)
        let sentenceStartNormalized = capitalizeAfterSentenceBoundary(textStartNormalized)
        let lineBreakNormalized = capitalizeAfterLineBreak(sentenceStartNormalized)
        let emojiBoundaryNormalized = capitalizeAfterEmojiBoundary(lineBreakNormalized)
        return capitalizeStandalonePronounI(in: emojiBoundaryNormalized)
    }

    private func capitalizeAtTextStart(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        guard let regex = Self.startOfTextRegex else { return text }

        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        guard let match = regex.firstMatch(in: text, options: [], range: range) else { return text }
        let token = firstToken(in: text)
        if isAddressOrURLToken(token)
            || stylizedCapitalizationPreserver.preservesExistingCasing(in: token) {
            return text
        }

        let prefix = nsText.substring(with: match.range(at: 1))
        let nextLetter = nsText.substring(with: match.range(at: 2)).uppercased()
        let mutable = NSMutableString(string: text)
        mutable.replaceCharacters(in: match.range, with: "\(prefix)\(nextLetter)")
        return mutable as String
    }

    private func capitalizeStandalonePronounI(in text: String) -> String {
        guard !text.isEmpty else { return text }
        guard let regex = Self.standaloneLowercasePronounRegex else { return text }

        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard !lines.isEmpty else { return text }

        let normalizedLines = lines.map { line -> String in
            guard !line.isEmpty else { return line }

            let nsLine = line as NSString
            let fullRange = NSRange(location: 0, length: nsLine.length)
            let matches = regex.matches(in: line, options: [], range: fullRange)
            guard !matches.isEmpty else { return line }

            let mutable = NSMutableString(string: line)
            for match in matches.reversed() {
                guard shouldCapitalizeStandalonePronounI(in: nsLine, matchRange: match.range) else { continue }
                mutable.replaceCharacters(in: match.range, with: "I")
            }
            return mutable as String
        }

        return normalizedLines.joined(separator: "\n")
    }

    private func capitalizeAfterSentenceBoundary(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        guard let boundaryRegex = Self.sentenceBoundaryRegex else { return text }

        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        let matches = boundaryRegex.matches(in: text, options: [], range: fullRange)
        guard !matches.isEmpty else { return text }

        let mutable = NSMutableString(string: text)
        for match in matches.reversed() {
            let tokenStart = match.range(at: 3).location
            let tokenTail = nsText.substring(with: NSRange(location: tokenStart, length: nsText.length - tokenStart))
            let firstToken = tokenTail.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
            if isAddressOrURLToken(firstToken)
                || stylizedCapitalizationPreserver.preservesExistingCasing(in: firstToken) {
                continue
            }

            let boundaryText = nsText.substring(with: match.range(at: 1))
            if boundaryText.first == "." {
                if isLikelyDomainBoundary(text, dotLocation: match.range(at: 1).location) {
                    continue
                }
                if isLikelyFilenameExtensionBoundary(text, dotLocation: match.range(at: 1).location) {
                    continue
                }
                if isDottedAbbreviationBoundary(text, dotLocation: match.range(at: 1).location) {
                    continue
                }

                let prefixText = nsText.substring(to: match.range(at: 1).location)
                let previousToken = prefixText.split(whereSeparator: \.isWhitespace).last.map(String.init) ?? ""
                if previousToken.contains("@") {
                    continue
                }
            }

            let prefix = nsText.substring(with: match.range(at: 1))
            let spacing = nsText.substring(with: match.range(at: 2))
            let separator = spacing.isEmpty ? " " : spacing
            let nextLetter = nsText.substring(with: match.range(at: 3)).uppercased()
            mutable.replaceCharacters(in: match.range, with: "\(prefix)\(separator)\(nextLetter)")
        }

        return mutable as String
    }

    private func capitalizeAfterLineBreak(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        guard let lineBreakRegex = Self.lineBreakRegex else { return text }

        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        let matches = lineBreakRegex.matches(in: text, options: [], range: fullRange)
        guard !matches.isEmpty else { return text }

        let mutable = NSMutableString(string: text)
        for match in matches.reversed() {
            let tokenStart = match.range(at: 3).location
            guard !lineStartsWithAddressOrURL(in: nsText, from: tokenStart) else { continue }
            let tokenTail = nsText.substring(with: NSRange(location: tokenStart, length: nsText.length - tokenStart))
            let firstToken = tokenTail.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
            guard !stylizedCapitalizationPreserver.preservesExistingCasing(in: firstToken) else { continue }
            let newline = nsText.substring(with: match.range(at: 1))
            let prefix = nsText.substring(with: match.range(at: 2))
            let nextLetter = nsText.substring(with: match.range(at: 3)).uppercased()
            mutable.replaceCharacters(in: match.range, with: "\(newline)\(prefix)\(nextLetter)")
        }

        return mutable as String
    }

    private func capitalizeAfterEmojiBoundary(_ text: String) -> String {
        let characters = Array(text)
        guard !characters.isEmpty else { return text }

        var characterStarts: [String.Index] = []
        var stringIndex = text.startIndex
        while stringIndex < text.endIndex {
            characterStarts.append(stringIndex)
            stringIndex = text.index(after: stringIndex)
        }

        var replacements: [(range: Range<String.Index>, replacement: String)] = []
        for index in characters.indices {
            guard isEmojiCharacter(characters[index]) else { continue }
            guard let nextIndex = nextNonHorizontalWhitespaceIndex(after: index, in: characters),
                  let nextScalar = characters[nextIndex].unicodeScalars.first,
                  nextScalar.properties.isLowercase else {
                continue
            }

            let token = tokenStarting(at: nextIndex, in: characters)
            guard !stylizedCapitalizationPreserver.preservesExistingCasing(in: token),
                  hasSentenceBoundaryBeforeEmoji(at: index, in: characters) else {
                continue
            }

            let nextStart = characterStarts[nextIndex]
            let nextEnd = text.index(after: nextStart)
            let nextCharacter = String(text[nextStart..<nextEnd])
            replacements.append((nextStart..<nextEnd, nextCharacter.uppercased()))
        }

        guard !replacements.isEmpty else { return text }

        var normalized = text
        for replacement in replacements.reversed() {
            normalized.replaceSubrange(replacement.range, with: replacement.replacement)
        }
        return normalized
    }

    private func lineStartsWithAddressOrURL(in text: NSString, from location: Int) -> Bool {
        guard location >= 0, location < text.length else { return false }
        let suffix = text.substring(with: NSRange(location: location, length: text.length - location))
        let line = suffix.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        let firstToken = firstToken(in: line)
        guard !firstToken.isEmpty else { return false }
        return isAddressOrURLToken(firstToken)
    }

    private func isAddressOrURLToken(_ token: String) -> Bool {
        let stripped = token.trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”‘’()[]{}.,;:!?"))
        guard !stripped.isEmpty else { return false }

        let lowered = stripped.lowercased()
        if lowered.contains("@") {
            let parts = lowered.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false)
            if parts.count == 2, !parts[0].isEmpty, parts[1].contains(".") {
                return true
            }
        }

        var candidate = lowered
        if candidate.hasPrefix("http://") {
            candidate.removeFirst("http://".count)
        } else if candidate.hasPrefix("https://") {
            candidate.removeFirst("https://".count)
        }
        if let hostOnly = candidate.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first {
            candidate = String(hostOnly)
        }

        let range = NSRange(location: 0, length: (candidate as NSString).length)
        if let domainRegex = Self.domainLikeTokenRegex,
           domainRegex.firstMatch(in: candidate, options: [], range: range) != nil {
            return true
        }
        return false
    }

    private func firstToken(in text: String) -> String {
        text
            .split(whereSeparator: \.isWhitespace)
            .first
            .map(String.init) ?? ""
    }

    private func shouldCapitalizeStandalonePronounI(in line: NSString, matchRange: NSRange) -> Bool {
        let start = matchRange.location
        let endExclusive = matchRange.location + matchRange.length
        guard start >= 0, endExclusive <= line.length else { return false }

        if start > 0, let previous = UnicodeScalar(line.character(at: start - 1)),
           "_$/@".unicodeScalars.contains(previous) {
            return false
        }
        if endExclusive < line.length, let next = UnicodeScalar(line.character(at: endExclusive)),
           "_$/@".unicodeScalars.contains(next) {
            return false
        }

        guard let tokenRange = tokenRange(containing: start, in: line) else { return false }
        let token = line.substring(with: tokenRange)
        if isAddressOrURLToken(token) {
            return false
        }
        if isLikelyTechnicalToken(token) {
            return false
        }

        return true
    }

    private func tokenRange(containing location: Int, in text: NSString) -> NSRange? {
        guard location >= 0, location < text.length else { return nil }

        var start = location
        while start > 0 {
            guard let scalar = UnicodeScalar(text.character(at: start - 1)),
                  !CharacterSet.whitespacesAndNewlines.contains(scalar) else {
                break
            }
            start -= 1
        }

        var end = location + 1
        while end < text.length {
            guard let scalar = UnicodeScalar(text.character(at: end)),
                  !CharacterSet.whitespacesAndNewlines.contains(scalar) else {
                break
            }
            end += 1
        }

        guard end > start else { return nil }
        return NSRange(location: start, length: end - start)
    }

    private func isLikelyTechnicalToken(_ token: String) -> Bool {
        let stripped = token.trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”‘’()[]{}.,;:!?"))
        guard !stripped.isEmpty else { return false }
        if stripped.contains("/") { return true }
        if stripped.contains("::") { return true }
        if stripped.contains("_") { return true }
        if stripped.contains("$") { return true }
        return false
    }

    private func isEmojiCharacter(_ character: Character) -> Bool {
        let scalars = Array(character.unicodeScalars)
        guard let baseScalar = scalars.first else { return false }
        if baseScalar.properties.isEmojiPresentation {
            return true
        }

        guard baseScalar.properties.isEmoji else { return false }
        return scalars.dropFirst().contains {
            $0.value == 0xFE0F || $0.value == 0x20E3
        }
    }

    private func nextNonHorizontalWhitespaceIndex(after index: Int, in characters: [Character]) -> Int? {
        var nextIndex = index + 1
        while nextIndex < characters.count, isHorizontalWhitespace(characters[nextIndex]) {
            nextIndex += 1
        }
        return nextIndex < characters.count ? nextIndex : nil
    }

    private func tokenStarting(at index: Int, in characters: [Character]) -> String {
        var endIndex = index
        while endIndex < characters.count,
              !characters[endIndex].unicodeScalars.allSatisfy({ CharacterSet.whitespacesAndNewlines.contains($0) }) {
            endIndex += 1
        }
        return String(characters[index..<endIndex])
    }

    private func hasSentenceBoundaryBeforeEmoji(at index: Int, in characters: [Character]) -> Bool {
        var previousIndex = index - 1
        while previousIndex >= 0 {
            let previousCharacter = characters[previousIndex]
            if isHorizontalWhitespace(previousCharacter) {
                previousIndex -= 1
                continue
            }
            if previousCharacter.unicodeScalars.allSatisfy({ CharacterSet.newlines.contains($0) }) {
                return true
            }
            if previousCharacter.unicodeScalars.allSatisfy({ Self.sentenceClosingPunctuation.contains($0) }) {
                previousIndex -= 1
                continue
            }
            return previousCharacter.unicodeScalars.contains { Self.sentenceTerminalPunctuation.contains($0) }
        }
        return true
    }

    private func isHorizontalWhitespace(_ character: Character) -> Bool {
        !character.unicodeScalars.isEmpty && character.unicodeScalars.allSatisfy {
            CharacterSet.whitespaces.contains($0)
        }
    }

    private func isLikelyDomainBoundary(_ text: String, dotLocation: Int) -> Bool {
        guard dotLocation >= 0 else { return false }
        let nsText = text as NSString
        guard dotLocation < nsText.length else { return false }
        guard dotLocation + 1 < nsText.length else { return false }

        guard let nextScalar = UnicodeScalar(nsText.character(at: dotLocation + 1)),
              Self.domainLabelCharacterSet.contains(nextScalar) else {
            return false
        }

        var start = dotLocation
        while start > 0 {
            guard let scalar = UnicodeScalar(nsText.character(at: start - 1)) else { break }
            if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                break
            }
            start -= 1
        }

        var end = dotLocation + 1
        while end < nsText.length {
            guard let scalar = UnicodeScalar(nsText.character(at: end)) else { break }
            if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                break
            }
            end += 1
        }

        let tokenRange = NSRange(location: start, length: end - start)
        guard tokenRange.length > 0 else { return false }

        let token = nsText.substring(with: tokenRange)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”‘’()[]{}"))
            .replacingOccurrences(
                of: #"[.,;:!?]+$"#,
                with: "",
                options: .regularExpression
            )
        guard !token.isEmpty, !token.contains("@"), token.contains(".") else { return false }

        guard let regex = Self.domainLikeTokenRegex else { return false }
        let fullRange = NSRange(location: 0, length: (token as NSString).length)
        guard regex.firstMatch(in: token, options: [], range: fullRange) != nil else { return false }

        let normalized = token.lowercased()
        if normalized.hasPrefix("http://") || normalized.hasPrefix("https://") || normalized.hasPrefix("www.") {
            return true
        }

        let dotCount = normalized.filter { $0 == "." }.count
        if dotCount >= 2 {
            return true
        }

        if dotCount == 1,
           WebsiteNormalizer.isLikelySentenceGlueJoin(
               token: normalized,
               in: nsText,
               tokenEnd: end
           ) {
            return false
        }

        guard let tld = normalized.split(separator: ".").last.map(String.init) else { return false }
        return WebsiteNormalizer.isLikelyTopLevelDomain(tld)
    }

    /// Whether the dot at `dotLocation` separates a file name from a recognized extension.
    func isLikelyFilenameExtensionBoundary(_ text: String, dotLocation: Int) -> Bool {
        let nsText = text as NSString
        guard dotLocation > 0, dotLocation + 1 < nsText.length else { return false }

        guard let previousScalar = UnicodeScalar(nsText.character(at: dotLocation - 1)),
              let nextScalar = UnicodeScalar(nsText.character(at: dotLocation + 1)),
              !CharacterSet.whitespacesAndNewlines.contains(previousScalar),
              !CharacterSet.whitespacesAndNewlines.contains(nextScalar) else {
            return false
        }

        var baseStart = dotLocation
        while baseStart > 0 {
            guard let scalar = UnicodeScalar(nsText.character(at: baseStart - 1)),
                  Self.filenameComponentCharacterSet.contains(scalar) else {
                break
            }
            baseStart -= 1
        }

        var extensionEnd = dotLocation + 1
        while extensionEnd < nsText.length {
            guard let scalar = UnicodeScalar(nsText.character(at: extensionEnd)),
                  Self.filenameComponentCharacterSet.contains(scalar) else {
                break
            }
            extensionEnd += 1
        }

        let baseLength = dotLocation - baseStart
        let extensionLength = extensionEnd - (dotLocation + 1)
        guard baseLength > 0, extensionLength > 0 else { return false }

        let extRange = NSRange(location: dotLocation + 1, length: extensionLength)
        let extensionToken = nsText.substring(with: extRange).lowercased()
        guard extensionToken.range(of: #"^[a-z0-9][a-z0-9_-]*$"#, options: .regularExpression) != nil else {
            return false
        }

        return FileExtensionRecognition.status(for: extensionToken) == .known
    }

    private func isDottedAbbreviationBoundary(_ text: String, dotLocation: Int) -> Bool {
        let nsText = text as NSString
        guard dotLocation >= 0, dotLocation < nsText.length else { return false }

        var start = dotLocation
        while start > 0 {
            guard let scalar = UnicodeScalar(nsText.character(at: start - 1)),
                  !CharacterSet.whitespacesAndNewlines.contains(scalar) else {
                break
            }
            start -= 1
        }

        let candidate = nsText.substring(
            with: NSRange(location: start, length: dotLocation - start + 1)
        ).trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”‘’()[]{}"))

        return candidate.range(
            of: #"^(?:\p{L}\.){2,}$"#,
            options: .regularExpression
        ) != nil
    }
}
