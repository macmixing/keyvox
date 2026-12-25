import Cocoa

/// Tells from the state of a text element before and after a paste whether the text arrived in it.
struct PasteInsertionComparator {
    private static let singleLineRoles: Set<String> = ["AXTextField", "AXSearchField", "AXIncrementor"]

    let axInspector: PasteAXInspecting

    func outcome(
        from initial: PasteMenuFallbackVerificationSnapshot,
        to current: PasteMenuFallbackVerificationSnapshot,
        expectedText: String
    ) -> PasteMenuFallbackVerificationOutcome {
        // The same words may already have been in front of the caret before the paste.
        guard !initial.hasSameState(as: current) else { return .none }

        if isTextBeforeCaret(expectedText, in: current)
            || didValueGainText(expectedText, from: initial, to: current) {
            return .expectedPayloadObserved
        }

        if let oldRange = initial.selectedRange, let currentRange = current.selectedRange,
           oldRange.location != currentRange.location || oldRange.length != currentRange.length {
            return .structuralInsertionObserved
        }

        if let oldLength = initial.valueLength, let currentLength = current.valueLength,
           oldLength != currentLength {
            return .structuralInsertionObserved
        }

        return .none
    }

    func isTextBeforeCaret(
        _ expectedText: String,
        in current: PasteMenuFallbackVerificationSnapshot
    ) -> Bool {
        let length = (expectedText as NSString).length
        guard length > 0, let caret = current.selectedRange?.location, caret >= length else { return false }

        if axInspector.stringForRange(
            CFRange(location: caret - length, length: length),
            element: current.element
        ) == expectedText {
            return true
        }

        guard let value = current.valueText as NSString? else { return false }
        let insertedRange = NSRange(location: caret - length, length: length)
        return NSMaxRange(insertedRange) <= value.length
            && value.substring(with: insertedRange) == expectedText
    }

    func didValueGainText(
        _ expectedText: String,
        from initial: PasteMenuFallbackVerificationSnapshot,
        to current: PasteMenuFallbackVerificationSnapshot
    ) -> Bool {
        guard !expectedText.isEmpty,
              let currentValue = current.valueText,
              let originalValue = initial.valueText else { return false }

        if let selectedRange = initial.selectedRange {
            let replacementRange = NSRange(location: selectedRange.location, length: selectedRange.length)
            let original = originalValue as NSString
            if replacementRange.location >= 0,
               NSMaxRange(replacementRange) <= original.length,
               currentValue == original.replacingCharacters(in: replacementRange, with: expectedText) {
                return true
            }
        }

        return currentValue != originalValue
            && !originalValue.contains(expectedText)
            && currentValue.contains(expectedText)
    }

    /// A field can change the letter case, spacing, or punctuation of the text it takes.
    func doesFieldHoldWords(
        of expectedText: String,
        in current: PasteMenuFallbackVerificationSnapshot
    ) -> Bool {
        let expectedWords = Self.lettersAndDigits(of: expectedText)
        guard !expectedWords.isEmpty, let value = current.valueText else { return false }
        return Self.lettersAndDigits(of: value).contains(expectedWords)
    }

    /// A single-line field can keep only the characters it allows, such as the digits of a sentence.
    func didFieldDropMostOfText(
        _ expectedText: String,
        from initial: PasteMenuFallbackVerificationSnapshot,
        to current: PasteMenuFallbackVerificationSnapshot
    ) -> Bool {
        guard axInspector.roleString(for: current.element).map(Self.singleLineRoles.contains) == true,
              let initialLength = initial.valueLength, let currentLength = current.valueLength,
              initial.valueText != current.valueText,
              !doesFieldHoldWords(of: expectedText, in: current) else { return false }
        let keptLength = currentLength - (initialLength - (initial.selectedRange?.length ?? 0))
        return keptLength * 2 < (expectedText as NSString).length
    }

    private static func lettersAndDigits(of text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }
}
