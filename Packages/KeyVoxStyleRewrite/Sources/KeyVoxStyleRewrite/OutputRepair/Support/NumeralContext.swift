import Foundation
import KeyVoxLinguistics

/// What a written number stands for, judged by the words around it. Counts follow AP style, but clock times, road
/// and room numbers, measurements and the parts of a longer figure are written the way the model chose.
final class NumeralContext {
    private static let clockPrepositions: Set<String> = ["at", "around", "before", "until", "till", "past"]
    private static let joiningWords: Set<String> = ["and", "or", "to"]
    /// Words that make the number before them a count whatever follows.
    private static let countingWords: Set<String> = ["of", "more", "less", "fewer"]
    private static let maximumWordsAfterPreposition = 2
    private static let clockHours = 1...12
    private static let feetMarks: Set<Character> = ["'", "’", "′", "″"]
    /// An address the detector always accepts, so what follows it shows whether a word can name a part of an address.
    private static let addressProbe = "100 Main Street"

    private static let dateDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
    private static let addressDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.address.rawValue)

    private(set) lazy var tokens = RepairTokenization.wordTokens(in: text)
    private let text: String
    private var countedByNextWord: [Int: Bool] = [:]
    private lazy var roles = RepairTokenization.taggedTokens(in: text).map(\.tag)

    init(text: String) {
        self.text = text
    }

    /// Whether a number below ten that the model wrote in digits should stay in digits.
    func keepsDigits(at index: Int) -> Bool {
        isPartOfFigure(index)
            || isJoined(index, to: isLongNumber)
            || precedesMagnitude(index) || isJoined(index, to: precedesMagnitude, backward: false)
            || isClockTime(index)
            || namesAddressPart(index)
    }

    /// Whether a number the model wrote in words is joined to one that stays in words, so digits would mix the two.
    func keepsWords(in run: Range<Int>) -> Bool {
        if isJoined(run.lowerBound, to: isLowNumberWord, forward: false) || isJoined(run.upperBound - 1, to: isLowNumberWord, backward: false) {
            return true
        }
        let partner = run.upperBound + 1
        return isJoiningWord(run.upperBound) && isSpaced(partner)
            && RepairNumberParsing.numericValue(for: tokens[partner]) == nil
            && detectsTime(from: max(tokens.startIndex, run.lowerBound - 1), through: partner, covering: run.lowerBound...partner)
    }

    static func isJoiningWord(_ token: RepairWordToken) -> Bool {
        joiningWords.contains(token.normalized)
    }

    /// Whether the word is a scale, which only makes a number with the word before it.
    static func isBareScale(_ token: RepairWordToken) -> Bool {
        RepairNumberParsing.canStartSpellOutIntegerParsing(token.text) && RepairNumberParsing.numericValue(for: token) == nil
    }

    // MARK: Figures

    private func isPartOfFigure(_ index: Int) -> Bool {
        let token = tokens[index]
        if token.text.count > 1 { return token.text.first?.isNumber == true && !token.text.contains(where: \.isLetter) }

        let before = text[..<token.range.lowerBound]
        let after = text[token.range.upperBound...]
        if CurrencyUnits.symbols.contains(where: { before.hasSuffix($0) }) { return true }
        if after.first == ",", after.dropFirst().first?.isNumber == true { return true }
        if before.last == ",", before.dropLast().last?.isNumber == true { return true }
        return after.first.map(Self.feetMarks.contains) == true
            || after.first == "\"" && !hasOpenQuote(before)
    }

    /// A quotation mark right after a digit stands for inches, so it opens and closes nothing.
    private func hasOpenQuote(_ text: Substring) -> Bool {
        !zip(" " + text, text).filter { $1 == "\"" && !$0.isNumber }.count.isMultiple(of: 2)
    }

    private func precedesMagnitude(_ index: Int) -> Bool {
        isSpaced(index + 1) && SpokenMagnitude.isMagnitude(tokens[index + 1])
    }

    private func isDigits(_ index: Int) -> Bool {
        tokens[index].text.allSatisfy { $0.isNumber || Self.feetMarks.contains($0) }
    }

    private func isLongNumber(_ index: Int) -> Bool {
        tokens[index].text.count > 1 && tokens[index].text.allSatisfy(\.isNumber)
    }

    private func isLowNumberWord(_ index: Int) -> Bool {
        guard isNumberWord(index), !(isSpaced(index) && isNumberWord(index - 1)), !(isSpaced(index + 1) && isNumberWord(index + 1)),
              let value = RepairNumberParsing.numericValue(for: tokens[index]) else {
            return false
        }
        return value < RepairNumberParsing.apStyleNumeralLowerBound
    }

    private func isNumberWord(_ index: Int) -> Bool {
        RepairNumberParsing.canStartSpellOutIntegerParsing(tokens[index].text)
    }

    // MARK: Neighbors

    /// Whether only spaces separate the token from the one before it.
    private func isSpaced(_ index: Int) -> Bool {
        guard index > tokens.startIndex, index < tokens.endIndex else { return false }
        return text[tokens[index - 1].range.upperBound..<tokens[index].range.lowerBound].allSatisfy(\.isWhitespace)
    }

    private func isJoiningWord(_ index: Int) -> Bool {
        isSpaced(index) && Self.isJoiningWord(tokens[index])
    }

    private func isJoined(_ index: Int, to matches: (Int) -> Bool, forward: Bool = true, backward: Bool = true) -> Bool {
        forward && isJoiningWord(index + 1) && isSpaced(index + 2) && matches(index + 2)
            || backward && isSpaced(index) && isJoiningWord(index - 1) && matches(index - 2)
    }

    // MARK: Clock times

    private func isClockTime(_ index: Int) -> Bool {
        guard isDigits(index), let hour = Int(tokens[index].text), Self.clockHours.contains(hour) else { return false }
        if isSpaced(index + 1), tokens[index + 1].normalized == "oclock" { return true }
        let readsAsTime = detectsTime(around: index)
        // Word roles take the longest to find, so they are only asked for when something hints at a time.
        guard readsAsTime || hasTimeHint(before: index), !countsNextWord(index) else { return false }
        if readsAsTime || followsClockPreposition(index) { return true }
        // The second of two times leans on the first.
        return [2, 3].contains { distance in
            let other = index - distance
            return other >= tokens.startIndex
                && (other + 1..<index).allSatisfy { [.conjunction, .adverb, .preposition].contains(roles[$0]) }
                && isClockTime(other)
        }
    }

    private func hasTimeHint(before index: Int) -> Bool {
        tokens[max(tokens.startIndex, index - Self.maximumWordsAfterPreposition - 1)..<index].contains {
            Self.clockPrepositions.contains($0.normalized) || $0.text.allSatisfy(\.isNumber)
        }
    }

    private func followsClockPreposition(_ index: Int) -> Bool {
        var position = index
        for _ in 0...Self.maximumWordsAfterPreposition where isSpaced(position) {
            position -= 1
            if Self.clockPrepositions.contains(tokens[position].normalized) { return true }
            guard [.adverb, .preposition, .particle, .interjection].contains(roles[position]) else { return false }
        }
        return false
    }

    /// Whether the next word is what the number counts. A word the date detector reads as part of the time is not.
    private func countsNextWord(_ index: Int) -> Bool {
        if let known = countedByNextWord[index] { return known }
        let counts = readsNextWordAsCounted(index)
        countedByNextWord[index] = counts
        return counts
    }

    private func readsNextWordAsCounted(_ index: Int) -> Bool {
        guard isSpaced(index + 1) else { return false }
        switch roles[index + 1] {
        case .noun, .adjective, .classifier, .number, .otherWord, nil:
            return !detectsTime(from: max(tokens.startIndex, index - 1), through: index + 1, covering: index...(index + 1))
        default:
            return Self.countingWords.contains(tokens[index + 1].normalized)
        }
    }

    private func detectsTime(around index: Int) -> Bool {
        let upperBound = min(tokens.endIndex - 1, index + 3)
        return detectsTime(from: max(tokens.startIndex, index - 1), through: upperBound, covering: index...index)
    }

    private func detectsTime(from start: Int, through end: Int, covering covered: ClosedRange<Int>) -> Bool {
        guard let detector = Self.dateDetector else { return false }
        let clause = String(text[tokens[start].range.lowerBound..<tokens[end].range.upperBound])
        let offset = tokens[start].range.lowerBound
        let lower = text.distance(from: offset, to: tokens[covered.lowerBound].range.lowerBound)
        let upper = text.distance(from: offset, to: tokens[covered.upperBound].range.upperBound)
        return detector.matches(in: clause, range: NSRange(clause.startIndex..., in: clause)).contains { match in
            guard let range = Range(match.range, in: clause) else { return false }
            return clause.distance(from: clause.startIndex, to: range.lowerBound) <= lower
                && clause.distance(from: clause.startIndex, to: range.upperBound) >= upper
        }
    }

    // MARK: Roads and rooms

    private func namesAddressPart(_ index: Int) -> Bool {
        guard let detector = Self.addressDetector, isSpaced(index) else {
            return false
        }
        let probe = "\(Self.addressProbe) \(tokens[index - 1].text) \(tokens[index].text)"
        let range = NSRange(probe.startIndex..., in: probe)
        return detector.matches(in: probe, range: range).contains { $0.range == range }
            && roles[index - 1] == .noun && !countsNextWord(index)
    }
}
