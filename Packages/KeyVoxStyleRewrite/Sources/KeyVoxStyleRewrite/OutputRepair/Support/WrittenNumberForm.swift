import Foundation

/// Writes dictated number words in the form the model picked, so a corrected number does not fall back to words.
enum WrittenNumberForm {
    /// Nil when the dictated words do not read as one number in that form.
    static func text(for dictated: [RepairWordToken], like written: String) -> String? {
        if case let .value(value)? = NumberEvidence.components(in: dictated)?.first {
            if String(value) == written.replacingOccurrences(of: ",", with: "") { return written }
            if dictated.contains(where: SpokenMagnitude.isMagnitude), let text = SpokenMagnitude.text(for: value) { return text }
        }
        // Digits in the dictation already have a form of their own, so only numbers said in words are put together.
        let words = dictated.filter { !$0.text.allSatisfy(\.isNumber) }
        guard !words.isEmpty, let values = spokenValues(in: dictated) else { return nil }
        if written.allSatisfy(\.isNumber) {
            return words.count == dictated.count ? figure(values, digitCount: written.count) : nil
        }

        let parts = written.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, parts.allSatisfy({ (1...2).contains($0.count) && $0.allSatisfy(\.isNumber) }) else { return nil }
        return clockTime(values)
    }

    /// Hundreds and years are often said as two numbers.
    private static func figure(_ values: [Int], digitCount: Int) -> String? {
        guard values.count == 2, (10...99).contains(values[1]) else { return nil }
        let isHundreds = (1...9).contains(values[0])
        let isYear = (10...20).contains(values[0]) && digitCount == 4
        return isHundreds || isYear ? "\(values[0])\(values[1])" : nil
    }

    private static func clockTime(_ values: [Int]) -> String? {
        guard let hour = values.first, (1...12).contains(hour) else { return nil }
        switch values.count {
        case 1: return "\(hour):00"
        case 2 where (10...59).contains(values[1]): return "\(hour):\(values[1])"
        case 3 where values[1] == 0 && (1...9).contains(values[2]): return "\(hour):0\(values[2])"
        default: return nil
        }
    }

    private static func spokenValues(in tokens: [RepairWordToken]) -> [Int]? {
        var values: [Int] = []
        var takesUnit = false
        for token in tokens {
            guard let value = NumberEvidenceRunAnalysis.isDroppedZeroPlaceholderCandidate(token)
                    ? 0 : RepairNumberParsing.numericValue(for: token) else {
                return nil
            }
            if takesUnit, (1...9).contains(value) {
                values[values.count - 1] += value
                takesUnit = false
            } else {
                values.append(value)
                takesUnit = (20...90).contains(value) && value.isMultiple(of: 10) && !token.text.allSatisfy(\.isNumber)
            }
        }
        return values
    }
}
