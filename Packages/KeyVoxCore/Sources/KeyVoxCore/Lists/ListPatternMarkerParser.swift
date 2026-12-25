import Foundation

struct ListPatternMarkerParser {
    private static let markerTokenPattern = #"(?:\d+|[\p{L}]+(?:-[\p{L}]+)?)"#
    private static let meridiemPattern = #"(?i)^(?:a\.?m\.?|p\.?m\.?)\b"#

    private static let leadingMarkerRegex: NSRegularExpression = {
        let pattern = "(?i)^\\s*(\(markerTokenPattern))"
        return try! NSRegularExpression(pattern: pattern)
    }()
    private static let markerRegex: NSRegularExpression = {
        let pattern =
            "(?i)(?:^|(?<=[\\s,;:]))" +
            "(\(markerTokenPattern))" +
            "(?=(?:\\s+|\\s*[\\.\\)\\:\\-,](?:\\s+|(?=\\p{L}))|\(WebsiteNormalizer.attachedDomainLookaheadPattern)))"
        return try! NSRegularExpression(pattern: pattern)
    }()
    private static let markerAttachedToDomainRegex: NSRegularExpression = {
        let pattern =
            "(?i)(?:[A-Z0-9\\-]+(?:\\.[A-Z0-9\\-]+)*\\.[A-Z]{2,})" +
            "(\(markerTokenPattern))" +
            "(?=(?:\\s+|\\s*[\\.\\)\\:\\-,](?:\\s+|(?=\\p{L}))))"
        return try! NSRegularExpression(pattern: pattern)
    }()
    private static let spokenTwoHomophoneRegex: NSRegularExpression = {
        let pattern =
            "(?i)(^|[\\s,;:])" +
            "(to)" +
            "(?:\\s+|\\s*[\\.\\)\\:\\-,](?:\\s+|(?=[A-Za-z]))|\(WebsiteNormalizer.attachedDomainLookaheadPattern))"
        return try! NSRegularExpression(pattern: pattern)
    }()
    private static let oneForOneRegex: NSRegularExpression = {
        let pattern = #"(?i)\b(?:one|1)\s+for\s+(?:one|1)\b"#
        return try! NSRegularExpression(pattern: pattern)
    }()

    /// Longest text, whitespace and hyphens aside, still checked as one spelled-out number. A match
    /// has to equal the spelling of an `Int`, and the system's spelling rules never use more than 539
    /// UTF-16 units for one in any locale, even with every accent stored as its own unit.
    static let maximumSpelledIntegerLength = 640

    private static let hyphen = unichar(UInt8(ascii: "-"))

    private static let formattersLock = NSLock()
    private static var formatters: [String: NumberFormatter] = [:]
    private static let maximumLocalizedNumberCacheEntries = 4_096
    private static var localizedNumberValues: [LocalizedNumberCacheKey: LocalizedNumberCacheValue] = [:]

    private struct LocalizedNumberCacheKey: Hashable {
        let localeIdentifier: String
        let token: String
    }

    private enum LocalizedNumberCacheValue {
        case number(Int)
        case notNumber
    }

    private static func formatterWithoutLock(for locale: Locale) -> NumberFormatter {
        let identifier = locale.identifier
        if let existing = formatters[identifier] {
            return existing
        }

        let formatter = NumberFormatter()
        formatter.numberStyle = .spellOut
        formatter.locale = locale
        formatters[identifier] = formatter
        return formatter
    }

    private static func formatter(for locale: Locale) -> NumberFormatter {
        formattersLock.lock()
        defer { formattersLock.unlock() }
        return formatterWithoutLock(for: locale)
    }

    private static func candidateLocales(from languageCode: String?) -> [Locale] {
        guard let languageCode = languageCode?.replacingOccurrences(of: "_", with: "-") else {
            return [.current]
        }

        let locale = Locale(identifier: languageCode)
        guard locale.identifier != Locale.current.identifier else {
            return [locale]
        }
        return [locale, .current]
    }

    static func parseMarkerValue(_ rawToken: String, languageCode: String? = nil) -> Int? {
        guard let value = parseLocalizedNumberValue(rawToken, languageCode: languageCode) else { return nil }
        guard value > 0 else { return nil }
        return value
    }

    static func parseLocalizedNumberValue(_ rawToken: String, languageCode: String? = nil) -> Int? {
        let token = rawToken
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !token.isEmpty else { return nil }

        if token.allSatisfy(\.isNumber) {
            guard let value = Int(token) else { return nil }
            return value
        }

        for locale in candidateLocales(from: languageCode) {
            formattersLock.lock()
            let cacheKey = LocalizedNumberCacheKey(
                localeIdentifier: locale.identifier,
                token: token
            )
            let cachedValue: LocalizedNumberCacheValue
            if let existing = localizedNumberValues[cacheKey] {
                cachedValue = existing
            } else {
                let numberFormatter = formatterWithoutLock(for: locale)
                let parsed = numberFormatter.number(from: token)
                let value = parsed?.intValue
                let roundTrip = value.flatMap { numberFormatter.string(from: NSNumber(value: $0)) }
                if let value,
                   let roundTrip,
                   normalizedSpokenToken(token) == normalizedSpokenToken(roundTrip) {
                    cachedValue = .number(value)
                } else {
                    cachedValue = .notNumber
                }
                if localizedNumberValues.count >= maximumLocalizedNumberCacheEntries {
                    localizedNumberValues.removeAll(keepingCapacity: true)
                }
                localizedNumberValues[cacheKey] = cachedValue
            }
            formattersLock.unlock()

            if case .number(let value) = cachedValue {
                return value
            }
        }

        return nil
    }

    static func parsesLocalizedFractionalNumber(_ rawToken: String, languageCode: String? = nil) -> Bool {
        let token = rawToken
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !token.isEmpty else { return false }
        guard !token.allSatisfy(\.isNumber) else { return false }

        for locale in candidateLocales(from: languageCode) {
            formattersLock.lock()
            let numberFormatter = formatterWithoutLock(for: locale)
            let parsed = numberFormatter.number(from: token)
            let roundTrip = parsed.flatMap { numberFormatter.string(from: $0) }
            formattersLock.unlock()

            guard let parsed, let roundTrip else { continue }
            guard parsed.decimalValue != Decimal(parsed.intValue) else { continue }
            guard normalizedSpokenToken(token) == normalizedSpokenToken(roundTrip) else { continue }
            return true
        }

        return false
    }

    static func matchesLocalizedIntegerValue(
        _ rawToken: String,
        value: Int,
        languageCode: String? = nil
    ) -> Bool {
        let token = rawToken
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !token.isEmpty else { return false }

        for locale in candidateLocales(from: languageCode) {
            formattersLock.lock()
            let numberFormatter = formatterWithoutLock(for: locale)
            let roundTrip = numberFormatter.string(from: NSNumber(value: value))
            formattersLock.unlock()

            guard let roundTrip else { continue }
            guard normalizedSpokenToken(token) == normalizedSpokenToken(roundTrip) else { continue }
            return true
        }

        return false
    }

    static func hasExplicitDelimitedMarkerPrefix(in text: String, languageCode: String?) -> Bool {
        guard let marker = leadingMarker(in: text, languageCode: languageCode) else { return false }
        let nsText = text as NSString
        let suffixStart = marker.tokenRange.location + marker.tokenRange.length
        let suffixLength = max(0, nsText.length - suffixStart)
        guard suffixLength > 0 else { return false }
        let suffix = nsText.substring(with: NSRange(location: suffixStart, length: suffixLength))
        let trimmed = suffix.trimmingCharacters(in: .whitespaces)
        guard let first = trimmed.first else { return false }
        return ".):-,".contains(first)
    }

    func markers(in text: String, languageCode: String? = nil) -> [ListPatternMarker] {
        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        let primaryMatches = Self.markerRegex.matches(in: text, options: [], range: range)
        let attachedMatches = Self.markerAttachedToDomainRegex.matches(in: text, options: [], range: range)
        let oneForOneRanges = Self.oneForOneRegex
            .matches(in: text, options: [], range: range)
            .map(\.range)

        var markers: [ListPatternMarker] = primaryMatches.compactMap { match -> ListPatternMarker? in
            let tokenRange = match.range(at: 1)
            guard tokenRange.location != NSNotFound else { return nil }

            guard let resolved = resolvedMarker(in: nsText, tokenRange: tokenRange, languageCode: languageCode) else {
                return nil
            }

            if resolved.isDigitToken && isLikelyTimeComponent(at: resolved.markerTokenStart, in: nsText) {
                return nil
            }
            if isLikelySimpleHourClockTime(number: resolved.number, contentStart: resolved.contentStart, in: nsText) {
                return nil
            }
            if resolved.isDigitToken && isLikelyCompactClockTime(token: resolved.token, contentStart: resolved.contentStart, in: nsText) {
                return nil
            }
            if resolved.number == 1,
               oneForOneRanges.contains(where: { NSLocationInRange(resolved.markerTokenStart, $0) }) {
                return nil
            }

            return ListPatternMarker(
                number: resolved.number,
                markerTokenStart: resolved.markerTokenStart,
                contentStart: resolved.contentStart
            )
        }

        markers.append(contentsOf: attachedMatches.compactMap { match -> ListPatternMarker? in
            let tokenRange = match.range(at: 1)
            guard tokenRange.location != NSNotFound else { return nil }
            guard let resolved = resolvedMarker(in: nsText, tokenRange: tokenRange, languageCode: languageCode) else {
                return nil
            }
            if isLikelySimpleHourClockTime(number: resolved.number, contentStart: resolved.contentStart, in: nsText) {
                return nil
            }
            if resolved.isDigitToken && isLikelyCompactClockTime(token: resolved.token, contentStart: resolved.contentStart, in: nsText) {
                return nil
            }
            if resolved.number == 1,
               oneForOneRanges.contains(where: { NSLocationInRange(resolved.markerTokenStart, $0) }) {
                return nil
            }

            return ListPatternMarker(
                number: resolved.number,
                markerTokenStart: resolved.markerTokenStart,
                contentStart: resolved.contentStart
            )
        })

        let spokenTwoMatches = Self.spokenTwoHomophoneRegex.matches(in: text, options: [], range: range)
        markers.append(contentsOf: spokenTwoMatches.compactMap { match -> ListPatternMarker? in
            let tokenRange = match.range(at: 2)
            guard tokenRange.location != NSNotFound else { return nil }

            let markerTokenStart = tokenRange.location
            guard let priorMarker = nearestPriorMarker(before: markerTokenStart, in: markers),
                  priorMarker.number == 1 else {
                return nil
            }

            guard looksLikeEmailListItemContent(
                in: nsText,
                contentStart: priorMarker.contentStart,
                markerTokenStart: markerTokenStart
            ) else {
                return nil
            }

            let contentStart = match.range.location + match.range.length
            guard looksLikeEmailListItemStart(in: nsText, from: contentStart) else {
                return nil
            }

            return ListPatternMarker(
                number: 2,
                markerTokenStart: markerTokenStart,
                contentStart: contentStart
            )
        })

        let sorted = markers.sorted {
            if $0.markerTokenStart != $1.markerTokenStart {
                return $0.markerTokenStart < $1.markerTokenStart
            }
            return $0.contentStart < $1.contentStart
        }

        var deduped: [ListPatternMarker] = []
        deduped.reserveCapacity(sorted.count)
        for marker in sorted where deduped.last?.markerTokenStart != marker.markerTokenStart {
            deduped.append(marker)
        }

        return removingLocalizedCompoundContinuations(from: deduped, in: nsText, languageCode: languageCode)
    }

    /// Whether the text in `range` is short enough to be a spelled-out integer. Leaves out at least
    /// the characters `normalizedSpokenToken` ignores, so spacing never counts against the limit.
    static func canSpellInteger(in range: NSRange, of nsText: NSString) -> Bool {
        guard range.length > maximumSpelledIntegerLength else { return true }

        var length = 0
        for index in range.location..<(range.location + range.length) {
            let unit = nsText.character(at: index)
            if unit == hyphen { continue }
            if let scalar = Unicode.Scalar(unit), CharacterSet.whitespacesAndNewlines.contains(scalar) { continue }
            length += 1
            if length > maximumSpelledIntegerLength { return false }
        }
        return true
    }

    private static func normalizedSpokenToken(_ token: String) -> String {
        token
            .lowercased()
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func resolvedMarker(
        in nsText: NSString,
        tokenRange: NSRange,
        languageCode: String?
    ) -> (number: Int, markerTokenStart: Int, contentStart: Int, token: String, isDigitToken: Bool)? {
        let token = nsText.substring(with: tokenRange).lowercased()
        if let number = Self.parseMarkerValue(token, languageCode: languageCode),
           let contentStart = contentStart(afterTokenRange: tokenRange, in: nsText) {
            return (
                number: number,
                markerTokenStart: tokenRange.location,
                contentStart: contentStart,
                token: token,
                isDigitToken: token.allSatisfy(\.isNumber)
            )
        }

        // Handle attached compact-domain cases like "threekeyvox.app":
        // recover a valid marker prefix and leave the domain token as content.
        let tokenNSString = token as NSString
        let trailingText = unbrokenText(from: tokenRange.location + tokenRange.length, in: nsText)

        // Every suffix ends with the token's last character, so when that one cannot lead
        // into a domain, no split can.
        guard !trailingText.isEmpty,
              WebsiteNormalizer.hasLeadingCompactDomainToken(
                in: tokenNSString.substring(from: tokenNSString.length - 1) + trailingText
              ) else {
            return nil
        }

        for splitOffset in stride(from: tokenNSString.length - 1, through: 1, by: -1) {
            let prefix = tokenNSString.substring(to: splitOffset)
            guard let number = Self.parseMarkerValue(prefix, languageCode: languageCode) else { continue }

            let suffix = tokenNSString.substring(from: splitOffset)
            let combined = suffix + trailingText
            guard WebsiteNormalizer.hasLeadingCompactDomainToken(in: combined) else { continue }

            let prefixRange = NSRange(location: tokenRange.location, length: splitOffset)
            guard let contentStart = contentStart(afterTokenRange: prefixRange, in: nsText) else { continue }

            return (
                number: number,
                markerTokenStart: tokenRange.location,
                contentStart: contentStart,
                token: prefix.lowercased(),
                isDigitToken: prefix.allSatisfy(\.isNumber)
            )
        }

        return nil
    }

    /// The text from `index` up to the next whitespace, which is as far as a domain can reach.
    private func unbrokenText(from index: Int, in nsText: NSString) -> String {
        let remaining = NSRange(location: index, length: nsText.length - index)
        let whitespace = nsText.rangeOfCharacter(from: .whitespacesAndNewlines, options: [], range: remaining)
        let end = whitespace.location == NSNotFound ? nsText.length : whitespace.location
        return nsText.substring(with: NSRange(location: index, length: end - index))
    }

    private func removingLocalizedCompoundContinuations(
        from markers: [ListPatternMarker],
        in nsText: NSString,
        languageCode: String?
    ) -> [ListPatternMarker] {
        guard markers.count > 1 else { return markers }

        var filtered: [ListPatternMarker] = []
        filtered.reserveCapacity(markers.count)
        for marker in markers {
            filtered.append(marker)
            if let spanRange = localizedIntegerSpanRangeEndingAtLast(
                in: filtered,
                nsText: nsText,
                languageCode: languageCode
            ) {
                filtered.removeSubrange(spanRange)
            }
        }
        return filtered
    }

    private func localizedIntegerSpanRangeEndingAtLast(
        in markers: [ListPatternMarker],
        nsText: NSString,
        languageCode: String?
    ) -> Range<Int>? {
        guard markers.count > 1, let marker = markers.last else { return nil }
        let spanEnd = ListPatternMarkerBounds.markerTokenEnd(for: marker, in: nsText)
        guard spanEnd > marker.markerTokenStart else { return nil }

        for startIndex in stride(from: markers.count - 2, through: 0, by: -1) {
            let startMarker = markers[startIndex]
            let spanRange = NSRange(
                location: startMarker.markerTokenStart,
                length: spanEnd - startMarker.markerTokenStart
            )
            // Earlier start markers only make the span longer.
            guard Self.canSpellInteger(in: spanRange, of: nsText) else { return nil }
            let span = nsText.substring(with: spanRange)
            let markerValueSum = markers[startIndex...].reduce(0) { $0 + $1.number }
            if Self.matchesLocalizedIntegerValue(span, value: markerValueSum, languageCode: languageCode) {
                return startIndex..<markers.count
            }
            if let parsedValue = Self.parseLocalizedNumberValue(span, languageCode: languageCode),
               Self.matchesLocalizedIntegerValue(span, value: parsedValue, languageCode: languageCode) {
                return startIndex..<markers.count
            }
        }

        return nil
    }

    private func contentStart(afterTokenRange tokenRange: NSRange, in nsText: NSString) -> Int? {
        var index = tokenRange.location + tokenRange.length
        let length = nsText.length

        var consumedSeparator = false
        while index < length {
            let character = nsText.substring(with: NSRange(location: index, length: 1))
            guard character.rangeOfCharacter(from: .whitespacesAndNewlines) != nil else { break }
            consumedSeparator = true
            index += 1
        }

        if index < length {
            let delimiter = nsText.substring(with: NSRange(location: index, length: 1))
            if ".):-,".contains(delimiter) {
                consumedSeparator = true
                index += 1
                while index < length {
                    let character = nsText.substring(with: NSRange(location: index, length: 1))
                    guard character.rangeOfCharacter(from: .whitespacesAndNewlines) != nil else { break }
                    consumedSeparator = true
                    index += 1
                }
            }
        }

        if consumedSeparator {
            return index
        }

        guard index < length else { return nil }
        let previewLength = min(120, length - index)
        let preview = nsText.substring(with: NSRange(location: index, length: previewLength))
        return WebsiteNormalizer.hasLeadingCompactDomainToken(in: preview) ? index : nil
    }

    private func nearestPriorMarker(before index: Int, in markers: [ListPatternMarker]) -> ListPatternMarker? {
        markers
            .filter { $0.markerTokenStart < index }
            .max { $0.markerTokenStart < $1.markerTokenStart }
    }

    private func looksLikeEmailListItemContent(in nsText: NSString, contentStart: Int, markerTokenStart: Int) -> Bool {
        guard contentStart < markerTokenStart, markerTokenStart <= nsText.length else { return false }

        let rawRange = NSRange(location: contentStart, length: markerTokenStart - contentStart)
        let rawContent = nsText.substring(with: rawRange)
        let collapsed = rawContent
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !collapsed.isEmpty else { return false }

        let punctuationStripped = collapsed
            .replacingOccurrences(
                of: #"[\"'”’\)\]\}]*[.,;:!?…]+[\"'”’\)\]\}]*$"#,
                with: "",
                options: .regularExpression
            )
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let emailLikePattern =
            #"(?i)^(?:[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}|[A-Z0-9._%+'\-]+(?:\s+[A-Z0-9._%+'\-]+){0,3}\s+at\s+[A-Z0-9\-]+(?:\.[A-Z0-9\-]+)+)$"#
        if punctuationStripped.range(of: emailLikePattern, options: .regularExpression) != nil {
            return true
        }
        return WebsiteNormalizer.isCompactDomainToken(punctuationStripped)
    }

    private func looksLikeEmailListItemStart(in nsText: NSString, from contentStart: Int) -> Bool {
        guard contentStart < nsText.length else { return false }

        let previewLength = min(100, nsText.length - contentStart)
        let preview = nsText.substring(with: NSRange(location: contentStart, length: previewLength))
        let emailLikePattern = #"(?i)^\s*(?:[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}|[A-Z0-9._%+'\-]+(?:\s+[A-Z0-9._%+'\-]+){0,3}\s+at\s+[A-Z0-9\-]+(?:\.[A-Z0-9\-]+)+)\b"#
        if preview.range(of: emailLikePattern, options: .regularExpression) != nil {
            return true
        }
        return WebsiteNormalizer.hasLeadingCompactDomainToken(in: preview)
    }

    private func isLikelyTimeComponent(at markerTokenStart: Int, in nsText: NSString) -> Bool {
        guard markerTokenStart >= 2 else { return false }

        let delimiterIndex = markerTokenStart - 1
        let delimiter = nsText.substring(with: NSRange(location: delimiterIndex, length: 1))
        guard delimiter == ":" || delimiter == "." || delimiter == "-" else {
            return false
        }

        let hourIndex = delimiterIndex - 1
        let hourCharacter = nsText.substring(with: NSRange(location: hourIndex, length: 1))
        return hourCharacter.range(of: #"^\d$"#, options: .regularExpression) != nil
    }

    private func isLikelyCompactClockTime(token: String, contentStart: Int, in nsText: NSString) -> Bool {
        guard token.allSatisfy(\.isNumber), (3...4).contains(token.count) else { return false }

        let hour: Int
        let minute: Int
        if token.count == 3 {
            hour = Int(token.prefix(1)) ?? -1
            minute = Int(token.suffix(2)) ?? -1
        } else {
            hour = Int(token.prefix(2)) ?? -1
            minute = Int(token.suffix(2)) ?? -1
        }
        guard (1...12).contains(hour), (0...59).contains(minute) else { return false }
        return previewStartsWithMeridiem(from: contentStart, in: nsText)
    }

    private func isLikelySimpleHourClockTime(number: Int, contentStart: Int, in nsText: NSString) -> Bool {
        guard (1...12).contains(number) else { return false }
        return previewStartsWithMeridiem(from: contentStart, in: nsText)
    }

    private func previewStartsWithMeridiem(from contentStart: Int, in nsText: NSString) -> Bool {
        guard contentStart < nsText.length else { return false }

        let previewLength = min(12, nsText.length - contentStart)
        let preview = nsText.substring(with: NSRange(location: contentStart, length: previewLength))
        return preview.range(of: Self.meridiemPattern, options: .regularExpression) != nil
    }

    private static func leadingMarker(in text: String, languageCode: String?) -> (value: Int, tokenRange: NSRange)? {
        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        guard let match = leadingMarkerRegex.firstMatch(in: text, options: [], range: range) else { return nil }
        let tokenRange = match.range(at: 1)
        guard tokenRange.location != NSNotFound else { return nil }
        let token = nsText.substring(with: tokenRange)
        guard let value = parseMarkerValue(token, languageCode: languageCode) else { return nil }
        return (value, tokenRange)
    }
}
