import Cocoa

/// Tells from the state of a text element before and after a paste whether the text arrived in it.
struct PasteInsertionComparator {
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
}
