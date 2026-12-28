import Foundation

/// Which words can make up one spelled-out number, and how far one number can run over them.
///
/// Refusing a phrase costs the spell-out formatter far more than reading one, so it is only asked
/// about phrases this grammar lets through. The formatter still decides what counts as a number.
struct SpelledNumberGrammar {
    private enum Word {
        case integer(Int)
        case scale(Int)
        case negative
        /// Read between two parts of a number.
        case connector
        /// Read at the end of a number, any number of times, without changing its value.
        case ending
    }

    private static let words: [String: Word] = {
        var words: [String: Word] = [:]
        let tens = stride(from: 20, to: 100, by: 10)
        for value in Array(0..<20) + Array(tens) {
            words[spelledWords(for: value).joined()] = .integer(value)
        }

        var scale = 100
        while case let spelled = spelledWords(for: scale), spelled.count == 2 {
            words[spelled[1]] = .scale(scale)
            // The formatter's ordinal rules reach a scale word only after a zero.
            words["\(spelled[1])th"] = .ending
            scale = scale == 100 ? 1_000 : scale * 1_000
        }

        if let negative = spelledWords(for: -1).first {
            words[negative] = .negative
        }
        for connector in ["and", "point"] { words[connector] = .connector }
        for ending in ["zeroth", "infinite"] { words[ending] = .ending }
        return words
    }()

    /// The value below the last scale word.
    private var groupValue = 0
    private var smallestScale = Int.max
    private var hasInteger = false
    private var isZero = false
    private var hasEnded = false

    static func integerValue(of word: String) -> Int? {
        guard case let .integer(value) = words[word] else { return nil }
        return value
    }

    /// Whether the word multiplies what is said before it, so on its own it is no number yet.
    static func isScale(_ word: String) -> Bool {
        if case .scale = words[word] { return true }
        return false
    }

    /// The one form of a lowercased text the formatter could read as a number.
    static func readableForm(of text: String) -> String? {
        let spelledWords = text.split { $0.isWhitespace || $0 == "-" }.map(String.init)
        var grammar = SpelledNumberGrammar()
        guard !spelledWords.isEmpty, spelledWords.allSatisfy({ grammar.read($0) }) else { return nil }
        guard spelledWords.count == 2, joinsWithHyphen(spelledWords[0], spelledWords[1]) else { return text }
        return text.replacingOccurrences(of: #"\s+"#, with: "-", options: .regularExpression)
    }

    /// The furthest index a number starting at `startIndex` can end at when its words are joined by spaces.
    static func phraseEnd<Tokens: RandomAccessCollection>(startingAt startIndex: Int, in tokens: Tokens) -> Int
    where Tokens.Element == RepairWordToken, Tokens.Index == Int {
        var grammar = SpelledNumberGrammar()
        var furthestEnd = startIndex
        var index = startIndex
        while index < tokens.endIndex {
            let word = tokens[index].text.lowercased()
            let completesTens = grammar.expectsUnit && integerValue(of: word) != nil
            guard grammar.read(word) else { break }
            // The formatter only reads tens and a unit joined by a hyphen, never inside a spaced phrase.
            if completesTens {
                return index == startIndex + 1 ? index + 1 : furthestEnd
            }
            index += 1
            if grammar.canEnd(after: word) {
                furthestEnd = index
            }
        }
        return furthestEnd
    }

    private static func joinsWithHyphen(_ first: String, _ second: String) -> Bool {
        guard let value = integerValue(of: first), value >= 20 else { return false }
        if case .scale = words[second] { return false }
        return true
    }

    private static func spelledWords(for value: Int) -> [String] {
        (RepairNumberParsing.spellOutString(for: value) ?? "").split(separator: " ").map(String.init)
    }

    private var expectsUnit: Bool {
        groupValue % 100 >= 20 && groupValue.isMultiple(of: 10)
    }

    private func canEnd(after word: String) -> Bool {
        switch Self.words[word] {
        case .integer, .scale, .ending: return true
        case .negative, .connector, nil: return false
        }
    }

    /// Reads the next word, or returns false when no number continues with it.
    private mutating func read(_ text: String) -> Bool {
        guard let word = Self.words[text] else { return false }

        switch word {
        case .ending:
            hasEnded = true
            return hasInteger
        case _ where hasEnded:
            return false
        case let .integer(value):
            guard !isZero else { return false }
            if value == 0 {
                guard !hasInteger else { return false }
                isZero = true
            } else {
                guard groupValue.isMultiple(of: 100) || (expectsUnit && value < 10) else { return false }
                groupValue += value
            }
            hasInteger = true
        case let .scale(scale):
            guard hasInteger else { return false }
            guard !isZero else { return true }
            if scale == 100 {
                guard (1..<10).contains(groupValue) else { return false }
                groupValue *= scale
            } else {
                guard groupValue > 0, scale < smallestScale else { return false }
                smallestScale = scale
                groupValue = 0
            }
        case .negative:
            return !hasInteger
        case .connector:
            return hasInteger
        }
        return true
    }
}
