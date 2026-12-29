import Foundation

/// What the words around a number say it is.
public enum NumberMeaning: Sendable {
    /// The value of something, or an amount of a unit.
    case value
    /// Either the value of something or the time at which it was so.
    case valueOrTime

    private struct Word {
        let text: String
        let lemma: String
        let role: LexicalRole?
        let range: NSRange

        var isNumber: Bool { role == .number || text.first?.isNumber == true }
    }

    /// Finds what the number at the range is said to be the value of, or the unit after it.
    /// The tokens are those of the whole text, with roles and lemmas.
    public init?(ofNumberAt number: NSRange, in text: String, tokens: [LinguisticToken]) {
        let string = text as NSString
        let words = tokens.map { token in
            let text = string.substring(with: token.range).lowercased()
            return Word(text: text, lemma: token.lemma?.lowercased() ?? text, role: token.role, range: token.range)
        }
        if let next = words.first(where: { $0.range.location >= NSMaxRange(number) }),
           next.role == .noun || next.role == .otherWord,
           Self.isJoined(NSMaxRange(number), next.range.location, in: string),
           QuantityWords.isUnit(next.text) || QuantityWords.isUnit(next.lemma) {
            self = .value
            return
        }

        var before = words.prefix { NSMaxRange($0.range) <= number.location }
        // Only the words of the same clause can say it.
        var start = number.location
        if let boundary = before.lastIndex(where: { word in
            defer { start = word.range.location }
            return !Self.isJoined(NSMaxRange(word.range), start, in: string)
        }) {
            before = before[(boundary + 1)...]
        }

        var preposition: String?
        var verb: Word?
        var isAtOnce = true
        while let word = before.last, !Self.isNoun(word, after: before.dropLast().last) {
            switch word.role {
            case _ where word.isNumber: break
            case .verb: verb = verb ?? word
            case .preposition where verb == nil && preposition == nil: preposition = word.text
            case .pronoun: return nil
            // What joins two numbers, such as the ends of a range, does not start a new clause.
            case .conjunction where before.dropLast().last?.isNumber != true: return nil
            default: isAtOnce = isAtOnce && (preposition == nil || verb != nil)
            }
            before.removeLast()
        }
        guard let governor = Self.governor(ofQuantityIn: before, isSubject: verb != nil) else { return nil }
        // A clock time follows the same word as a level something is at. Only being, staying, or being put there sets it.
        let isClockTime = preposition != nil && preposition == RelativeDayNames.clockPreposition
        let setting = verb ?? governor.last
        let isSet = isAtOnce && setting.map { $0.lemma == "be" || QuantityWords.setsValue($0.lemma) || QuantityWords.setsValue($0.text) } == true
        self = isClockTime && !isSet ? .valueOrTime : .value
    }

    /// Whether a word with no noun after it is one. Between an article and something else, nothing but a noun can stand.
    private static func isNoun(_ word: Word, after previous: Word?) -> Bool {
        word.role == .noun || previous?.role == .determiner && [.adjective, .verb].contains(word.role)
    }

    /// The words before the noun phrase at the end of the words, when that phrase is about something with a value. The
    /// subject of a verb is the noun that the phrases after it belong to, not the last one.
    private static func governor(ofQuantityIn words: ArraySlice<Word>, isSubject: Bool) -> ArraySlice<Word>? {
        var words = words
        var isQuantity = false
        while let noun = words.last, isNoun(noun, after: words.dropLast().last) {
            let previous = words.dropLast().last
            isQuantity = [noun.lemma, noun.text].contains { name in
                QuantityWords.isQuantity(name) || previous.map { QuantityWords.isQuantity("\($0.text) \(name)") } == true
            }
            // The rest of the phrase only describes the noun.
            words = words.dropLast()
            while let word = words.last, [.noun, .adjective].contains(word.role) { words.removeLast() }
            while let word = words.last, [.determiner, .adjective, .adverb, .number].contains(word.role) { words.removeLast() }
            guard isSubject else { break }
            if words.last?.role == .preposition {
                while let word = words.last, [.preposition, .determiner, .adverb, .adjective].contains(word.role) { words.removeLast() }
            } else if isQuantity {
                break
            }
        }
        return isQuantity ? words : nil
    }

    /// Whether nothing but spaces, or the separator inside a number, stands between two places in the text.
    private static func isJoined(_ end: Int, _ start: Int, in text: NSString) -> Bool {
        guard end < start else { return true }
        let between = text.substring(with: NSRange(location: end, length: start - end))
        if between.allSatisfy(\.isWhitespace) { return true }
        let isInsideNumber = end > 0 && start < text.length
            && [end - 1, start].allSatisfy { text.substring(with: NSRange(location: $0, length: 1)).first?.isNumber == true }
        return isInsideNumber && between.count == 1
    }
}
