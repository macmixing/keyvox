import Foundation

enum NumberEvidence {
    enum Component: Equatable {
        case value(Int)
        case separator
    }

    static func components(in tokens: [RepairWordToken]) -> [Component]? {
        guard !tokens.isEmpty else { return nil }

        if let value = RepairNumberParsing.parsedSpellOutNumberPhrase(tokens) {
            return [.value(value)]
        }
        if let value = parsedConnectorNumberPhrase(in: tokens) {
            return [.value(value)]
        }

        if tokens.contains(where: RepairNumberParsing.isSpellOutDecimalSeparator) {
            return separatedComponents(in: tokens)
        }

        var components: [Component]?
        for token in tokens {
            if let value = RepairNumberParsing.numericValue(for: token) {
                components = (components ?? []) + [.value(value)]
            } else {
                components = nil
                break
            }
        }

        if let components {
            if let digitSequence = digitSequenceComponents(in: tokens) {
                return digitSequence
            }
            return components
        }

        if let digitSequence = digitSequenceComponents(in: tokens) {
            return digitSequence
        }

        return nil
    }

    static func parsedValue(in tokens: [RepairWordToken], impliesOne: Bool = false) -> Int? {
        let texts = tokens.map(\.text)
        if texts.allSatisfy({ $0.allSatisfy(\.isNumber) }) {
            return Int(texts.joined())
        }
        if let numberPhrase = RepairNumberParsing.parsedSpellOutNumberPhrase(tokens) {
            return numberPhrase
        }
        if !texts.contains(where: { $0.allSatisfy(\.isNumber) }),
           let cardinal = SpokenCardinal.value(ofWords: tokens.map(\.normalized), impliesOne: impliesOne) {
            return cardinal
        }
        return RepairNumberParsing.parsedDigitSequence(from: tokens.lazy.map(\.text))
    }

    static func isEquivalent(
        _ leftEvidence: [Component],
        _ rightEvidence: [Component],
        leftRun: [RepairWordToken],
        rightRun: [RepairWordToken],
        leftText: String,
        rightText: String
    ) -> Bool {
        let leftDecimalText = decimalReplacementText(evidence: leftEvidence, tokens: leftRun)
        let rightDecimalText = decimalReplacementText(evidence: rightEvidence, tokens: rightRun)
        if let leftDecimalText,
           let rightDecimalText,
           leftDecimalText != rightDecimalText {
            return false
        }

        if leftEvidence == rightEvidence {
            return true
        }

        let leftAlternatives = alternatives(leftEvidence, tokens: leftRun, in: leftText)
        let rightAlternatives = alternatives(rightEvidence, tokens: rightRun, in: rightText)
        return !leftAlternatives.isDisjoint(with: rightAlternatives)
    }

    static func canonicalReplacementText(
        evidence: [Component],
        tokens: [RepairWordToken],
        sourceText: String,
        sourceRange: Range<String.Index>
    ) -> String {
        if let decimalText = decimalReplacementText(evidence: evidence, tokens: tokens) {
            return decimalText
        }

        if tokens.count > 1,
           evidence.count == 1,
           case let .value(value) = evidence[0] {
            return String(value)
        }

        return String(sourceText[sourceRange])
    }

    static func decimalReplacementText(evidence: [Component], tokens: [RepairWordToken]) -> String? {
        guard let separatorIndex = evidence.firstIndex(of: .separator),
              separatorIndex == 1,
              evidence[(separatorIndex + 1)...].contains(.separator) == false else {
            return nil
        }

        guard case let .value(major) = evidence[0] else {
            return nil
        }

        let minorEvidence = evidence[(separatorIndex + 1)...]
        // The words of the whole part can stand for one value, so the digits are lined up from the end.
        let minorTokens = tokens.suffix(minorEvidence.count)
        var minorParts: [String] = []
        for (component, token) in zip(minorEvidence, minorTokens) {
            guard case let .value(value) = component,
                  (0..<100).contains(value) else {
                return nil
            }
            if token.text.allSatisfy(\.isNumber) {
                minorParts.append(token.text)
            } else {
                minorParts.append(String(value))
            }
        }

        guard !minorParts.isEmpty else {
            return nil
        }

        return "\(major).\(minorParts.joined())"
    }

    /// The number as written, with the decimal point in front of one that was written without its zero.
    static func writtenRange(of tokens: [RepairWordToken], in text: String) -> Range<String.Index> {
        let range = tokens[0].range.lowerBound..<tokens[tokens.count - 1].range.upperBound
        let before = text[..<range.lowerBound]
        guard before.last == ".", tokens[0].text.allSatisfy(\.isNumber), before.dropLast().last?.isWhitespace != false else {
            return range
        }
        return text.index(before: range.lowerBound)..<range.upperBound
    }

    private static func alternatives(
        _ evidence: [Component],
        tokens: [RepairWordToken],
        in text: String
    ) -> Set<String> {
        var alternatives: Set<String> = []

        let values = evidence.compactMap { component -> Int? in
            if case let .value(value) = component {
                return value
            }
            return nil
        }
        if values.count == evidence.count {
            alternatives.insert(values.map(String.init).joined())
            alternatives.formUnion(groupedNumberAlternatives(values))
        }

        if evidence.contains(.separator) {
            alternatives.insert(valueText(evidence))
            // Thousands are often written with their separator, which reads as a gap between digits below.
            if case let .value(major)? = evidence.first, major >= 1_000 {
                let grouped = MoneyFormatting.grouped(major).replacingOccurrences(of: ",", with: ".")
                alternatives.insert(grouped + valueText(Array(evidence.dropFirst())))
            }
            // A decimal said without its zero is written with one.
            if evidence.first == .separator, values.count == evidence.count - 1 {
                alternatives.formUnion(groupedNumberAlternatives(values).map { "0.\($0)" })
            }
            // Several numbers in a row are each read by themselves.
            let numbers = separateNumbers(in: tokens, text: text)
            if numbers.count > 1 {
                let readings = numbers.compactMap { number in
                    components(in: number).map { decimalReplacementText(evidence: $0, tokens: number) ?? valueText($0) }
                }
                if readings.count == numbers.count { alternatives.insert(readings.joined(separator: ".")) }
            }
        }

        let range = writtenRange(of: tokens, in: text)
        let runText = String(text[range])
        if let wholeRunValue = RepairNumberParsing.parsedSpellOutInteger(runText) {
            alternatives.insert(String(wholeRunValue))
        }
        if let digitSequence = RepairNumberParsing.parsedDigitSequence(from: tokens.map(\.text)) {
            alternatives.insert(String(digitSequence))
        }

        let literal = text[range].map { character -> Character in
            character.isNumber ? character : "."
        }
        let writtenDigits = String(literal).split(separator: ".").joined(separator: ".")
        alternatives.insert(range.lowerBound < tokens[0].range.lowerBound ? "0.\(writtenDigits)" : writtenDigits)

        return alternatives
    }

    private static func separateNumbers(in tokens: [RepairWordToken], text: String) -> [[RepairWordToken]] {
        tokens.reduce(into: []) { numbers, token in
            if let previous = numbers.last?.last,
               RepairNumberParsing.isNumberRunSeparator(between: previous, and: token, in: text) {
                numbers[numbers.count - 1].append(token)
            } else {
                numbers.append([token])
            }
        }
    }

    private static func valueText(_ evidence: [Component]) -> String {
        evidence.map { component in
            if case let .value(value) = component { return String(value) }
            return "."
        }.joined()
    }

    /// Tens and a unit that can each be read apart double the readings, so a longer run only gets the plain one.
    private static let maximumOptionalGroups = 6

    private static func groupedNumberAlternatives(_ values: [Int]) -> Set<String> {
        guard !values.isEmpty else { return [] }

        func canGroup(at index: Int) -> Bool {
            let nextIndex = index + 1
            return nextIndex < values.count
                && values[index].isMultiple(of: RepairNumberParsing.apStyleNumeralLowerBound)
                && values[index] >= RepairNumberParsing.apStyleNumeralLowerBound
                && values[index] < RepairNumberParsing.apStyleNumeralLowerBound * RepairNumberParsing.apStyleNumeralLowerBound
                && values[nextIndex] > 0
                && values[nextIndex] < RepairNumberParsing.apStyleNumeralLowerBound
        }
        let readsApart = values.indices.filter(canGroup).count <= maximumOptionalGroups

        var alternatives: Set<String> = []
        func collect(index: Int, groups: [Int]) {
            if index == values.count {
                alternatives.insert(groups.map(String.init).joined())
                return
            }

            let groupsHere = canGroup(at: index)
            if readsApart || !groupsHere {
                collect(index: index + 1, groups: groups + [values[index]])
            }
            if groupsHere {
                collect(index: index + 2, groups: groups + [values[index] + values[index + 1]])
            }
        }

        collect(index: 0, groups: [])
        return alternatives
    }

    /// The numbers between the decimal separators. A number said in several words counts as one, and after a
    /// separator the letter that is often said for a zero counts as one too.
    private static func separatedComponents(in tokens: [RepairWordToken]) -> [Component]? {
        var components: [Component] = []
        var index = tokens.startIndex
        while index < tokens.endIndex {
            if RepairNumberParsing.isSpellOutDecimalSeparator(tokens[index]) {
                components.append(.separator)
                index += 1
                continue
            }
            let end = tokens[index...].firstIndex(where: RepairNumberParsing.isSpellOutDecimalSeparator) ?? tokens.endIndex
            let part = Array(tokens[index..<end])
            // A scale after the digits changes the value, which the digits alone do not show.
            guard components.isEmpty || !part.contains(where: SpokenCardinal.isScale) else { return nil }
            // The article that stands for one is not part of the run.
            if let value = SpokenCardinal.value(ofWords: part.map(\.normalized), impliesOne: components.isEmpty) {
                components.append(.value(value))
            } else {
                for (offset, token) in part.enumerated() {
                    let isZero = !components.isEmpty && NumberEvidenceRunAnalysis.isDroppedZeroPlaceholderCandidate(token)
                    guard let value = isZero ? 0 : RepairNumberParsing.numericValue(for: token) else { return nil }
                    // A unit after its tens belongs to them.
                    if offset > 0, case let .value(tens)? = components.last,
                       SpokenCardinal.value(ofWords: part[(offset - 1)...offset].map(\.normalized), impliesOne: false) == tens + value {
                        components[components.count - 1] = .value(tens + value)
                    } else {
                        components.append(.value(value))
                    }
                }
            }
            index = end
        }
        return components
    }

    private static func digitSequenceComponents(in tokens: [RepairWordToken]) -> [Component]? {
        guard tokens.count > 1,
              let value = RepairNumberParsing.parsedDigitSequence(from: tokens.map(\.text)) else {
            return nil
        }
        return [.value(value)]
    }

    private static func parsedConnectorNumberPhrase(in tokens: [RepairWordToken]) -> Int? {
        RepairNumberParsing.parsedConnectorNumberRun(tokens)
    }
}
