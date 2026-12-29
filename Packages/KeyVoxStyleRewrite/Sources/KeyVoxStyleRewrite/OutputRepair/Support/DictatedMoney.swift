import Foundation
import KeyVoxLinguistics

/// Tells which numbers of a dictation are money. A currency said with a number settles it. Without one, a number
/// that counts something is not money, and any other number only is when the words near it are about money.
struct DictatedMoney {
    private static let rangeWords: Set<String> = ["to", "or"]
    private static let changeWords: Set<String> = ["from", "to", "by"]
    private static let countedGroups: Set<String> = ["them", "us", "you", "these", "those"]
    private static let singlePersons: Set<String> = ["i", "he", "she"]
    private static let contractedForms: Set<String> = ["i'm", "he's", "she's"]
    private static let approximations: Set<String> = ["about", "around", "over", "under"]
    private static let maximumParallelWords = 3
    private static let maximumWordsBeforeCounted = 3
    /// How far apart two amounts of the same kind can be, so that a thousand said with one is meant for both.
    private static let sameScale: ClosedRange<Decimal> = 0.1...10

    let numbers: [SpokenNumber]
    let text: String
    private let tokens: [RepairTaggedToken]
    /// The words of each number, without its currency.
    private let words: [Range<Int>]
    private let sentences: [Range<Int>]

    init(text: String) {
        self.text = text
        let tokens = RepairTokenization.taggedTokens(in: text)
        let numbers = MoneyDriftRepair.dictatedNumbers(in: text)
        var start = 0
        let words = numbers.map { number in
            while start < tokens.count, tokens[start].token.range.upperBound <= number.range.lowerBound { start += 1 }
            var end = start
            while end < tokens.count, tokens[end].token.range.lowerBound < number.range.upperBound { end += 1 }
            return start..<end
        }
        self.numbers = numbers
        self.tokens = tokens
        self.words = words

        // A point in front of the digits belongs to the number.
        func gapEnd(before token: Int) -> String.Index {
            let number = words.firstIndex { $0.lowerBound == token }
            return max(number.map { numbers[$0].range.lowerBound } ?? tokens[token].token.range.lowerBound,
                       tokens[token - 1].token.range.upperBound)
        }
        var sentences: [Range<Int>] = []
        var sentenceStart = 0
        for index in tokens.indices.dropFirst()
        where SentencePunctuation.endsSentence(in: text[tokens[index - 1].token.range.upperBound..<gapEnd(before: index)])
            && !words.contains(where: { $0.contains(index) && $0.contains(index - 1) }) {
            sentences.append(sentenceStart..<index)
            sentenceStart = index
        }
        self.sentences = sentences + [sentenceStart..<tokens.count]
    }

    func isMoney(_ index: Int) -> Bool {
        let group = group(of: index)
        if group.contains(where: hasCurrency) { return true }
        if group.contains(where: { countsNextWord($0) || isCountedByVerb($0) || measuresNoun($0) || namesNoun($0) || describesPerson($0) }) { return false }

        let sentence = sentence(of: index)
        if let counted = countedNumber(in: sentence, besides: index) {
            // A word that is also said about the counted things says nothing new about this number.
            let (clause, other) = (clause(of: index), clause(of: counted))
            let known = clause.overlaps(other) ? [] : Set(other.map { tokens[$0].lemma })
            return clause.contains { isAboutMoney($0) && !known.contains(tokens[$0].lemma) }
        }
        if sentence.contains(where: isAboutMoney) { return true }
        return !hasOwnSubject(index) && previousSentence(sentence).contains(where: isAboutMoney)
    }

    /// Whether a thousand was only said with another amount next to this one, so the number alone is not the price.
    func leavesOutScale(_ index: Int) -> Bool {
        if missesScale(index) { return true }
        let sentence = sentence(of: index)
        return numbers.indices.contains { other in
            other != index && sentence.contains(words[other].lowerBound)
                && numbers[other].values == numbers[index].values && !numbers[index].values.isEmpty
                && !hasCurrency(index) && missesScale(other)
        }
    }

    /// Whether numbers next to each other belong to one range or list.
    func areSaidTogether(_ range: ClosedRange<Int>) -> Bool {
        zip(range, range.dropFirst()).allSatisfy { left, right in
            let between = words[left].upperBound..<words[right].lowerBound
            return isJoined(left, to: right)
                || between.count == 1 && isSpaced(between.lowerBound) && isSpaced(between.upperBound)
                    && SpokenCardinal.isConnector(tokens[between.lowerBound].token)
        }
    }

    /// The whole amount a pair of numbers stands for, with the words that are not read as a number.
    func phrase(
        of range: ClosedRange<Int>,
        writtenAt written: Range<String.Index>,
        in rewritten: String,
        isScaled: Bool
    ) -> DictatedAmountPhrase {
        DictatedAmountPhrase(
            number: words[range.lowerBound].lowerBound..<words[range.upperBound].upperBound,
            in: tokens.map(\.token),
            text: text,
            written: written,
            rewritten: rewritten,
            isScaled: isScaled
        )
    }

    // MARK: Currency

    /// The currency said with the number, when its words do not leave open which one it is.
    func currency(of index: Int) -> DictatedCurrency? {
        DictatedCurrency(of: numbers[index], at: words[index], in: tokens, text: text, isSpaced: isSpaced)
    }

    /// The currency said with the number, or with the only other one of its range or list that has one.
    func sharedCurrency(of index: Int) -> DictatedCurrency? {
        if hasCurrency(index) { return currency(of: index) }
        let others = group(of: index).filter(hasCurrency)
        return others.count == 1 ? currency(of: others[0]) : nil
    }

    func hasCurrency(_ index: Int) -> Bool {
        if numbers[index].symbol != nil || currency(of: index) != nil { return true }
        let next = words[index].upperBound
        // A part can be one of a whole amount of money, as in two thirds of a dollar.
        if next + 3 < tokens.count, tokens[next + 1].token.normalized == "of", CurrencyUnits.unit(for: tokens[next + 3]) != nil,
           (next...next + 3).allSatisfy(isSpaced), SpokenFraction.isPart(tokens[next].token) {
            return true
        }
        // The name of a country can stand before its currency.
        return next + 1 < tokens.count && isSpaced(next) && isSpaced(next + 1)
            && [.adjective, .noun].contains(tokens[next].tag) && CurrencyUnits.unit(for: tokens[next + 1]) != nil
    }

    private func isAboutMoney(_ token: Int) -> Bool {
        MoneyWords.contains(tokens[token]) || isCurrencyUnit(token)
            || numbers.indices.contains { numbers[$0].symbol != nil && words[$0].contains(token) }
    }

    /// A unit that is also another word only means money right behind its number.
    private func isCurrencyUnit(_ token: Int) -> Bool {
        CurrencyUnits.unit(for: tokens[token]) != nil && !CurrencyUnits.hasOtherMeaning(tokens[token].token.normalized)
    }

    // MARK: Counts

    private func countsNextWord(_ index: Int) -> Bool {
        var next = words[index].upperBound
        guard next < tokens.count, isSpaced(next) else {
            return next <= tokens.count && text[tokens[next - 1].token.range.upperBound...].hasPrefix("%")
        }
        if tokens[next].token.normalized == "of" {
            return next + 1 < tokens.count && Self.countedGroups.contains(tokens[next + 1].token.normalized)
        }
        if MeasureUnits.contains(tokens[next].token.normalized) { return true }
        // One is the only number in front of a single thing.
        let isOne = numbers[index].values == [1]
        for _ in 0...Self.maximumWordsBeforeCounted {
            guard CurrencyUnits.unit(for: tokens[next]) == nil else { return false }
            if isPlural(next) || isOne && tokens[next].tag == .noun { return true }
            guard describesCounted(next), next + 1 < tokens.count, isSpaced(next + 1) else { return false }
            next += 1
        }
        return false
    }

    /// Whether the word can stand between a number and what it counts, such as an action done to it.
    private func describesCounted(_ token: Int) -> Bool {
        switch tokens[token].tag {
        case .adjective, .adverb, .noun: true
        case .verb: ["ed", "en", "ing"].contains { tokens[token].token.normalized.hasSuffix($0) }
        default: false
        }
    }

    /// There are so many of something, even when it was named before.
    private func isCountedByVerb(_ index: Int) -> Bool {
        guard let verb = verb(before: index) else { return false }
        if tokens[verb].token.normalized == "theres" { return true }
        return verb > 0 && tokens[verb].lemma == "be" && tokens[verb - 1].token.normalized == "there"
    }

    /// Whether the sentence says what the number is, so it does not go on about something named before.
    private func hasOwnSubject(_ index: Int) -> Bool {
        guard let verb = verb(before: index), isSpaced(verb) else { return false }
        return tokens[verb].lemma == "be" && tokens[verb - 1].tag == .noun
    }

    /// The word before the number and anything like about or at in front of it.
    private func verb(before index: Int) -> Int? {
        var previous = words[index].lowerBound - 1
        while previous > 0, isSpaced(previous + 1), [.adverb, .preposition].contains(tokens[previous].tag) { previous -= 1 }
        return previous >= 0 && isSpaced(previous + 1) ? previous : nil
    }

    /// Whether the number says how much of a unit there is, as in hours that go from one number to another.
    private func measuresNoun(_ index: Int) -> Bool {
        let noun = words[index].lowerBound - 2
        return noun >= 0 && isSpaced(noun + 1) && isSpaced(noun + 2)
            && Self.changeWords.contains(tokens[noun + 1].token.normalized)
            && MeasureUnits.contains(tokens[noun].token.normalized)
            && !words.contains { $0.upperBound == noun }
    }

    /// Whether the number says what a person is, such as their age. What follows it can still make it an amount, as in
    /// a person who is so much behind on something.
    private func describesPerson(_ index: Int) -> Bool {
        let next = words[index].upperBound
        guard !isSpaced(next) || ![.adjective, .preposition, .particle].contains(tokens[next].tag) else { return false }
        var verb = words[index].lowerBound - 1
        while verb > 0, isSpaced(verb + 1),
              tokens[verb].tag == .adverb || Self.approximations.contains(tokens[verb].token.normalized) { verb -= 1 }
        guard verb >= 0, isSpaced(verb + 1) else { return false }
        if Self.contractedForms.contains(tokens[verb].token.text.lowercased().replacingOccurrences(of: "’", with: "'")) { return true }
        return tokens[verb].lemma == "be" && isSpaced(verb) && Self.singlePersons.contains(tokens[verb - 1].token.normalized)
    }

    /// Whether the number tells which one of its kind the noun before it is, as in page 5. Such a noun has no article.
    private func namesNoun(_ index: Int) -> Bool {
        let noun = words[index].lowerBound - 1
        guard noun >= 0, isSpaced(noun + 1), tokens[noun].tag == .noun || tokens[noun].hasUnknownRole,
              !isPlural(noun), !isAboutMoney(noun) else { return false }
        // It then starts what is said, or follows a preposition.
        guard isSpaced(noun), tokens[noun - 1].tag != .conjunction else { return true }
        // The noun can also belong to a word about money, as in the cost of something.
        return tokens[noun - 1].tag == .preposition && !(noun > 1 && isAboutMoney(noun - 2))
    }

    /// Another number of the sentence that counts something this one can stand for as well.
    private func countedNumber(in sentence: Range<Int>, besides index: Int) -> Int? {
        let others = numbers.indices.filter { $0 != index && sentence.contains(words[$0].lowerBound) }
        guard !others.contains(where: hasCurrency) else { return nil }
        return others.first { other in
            guard countsNextWord(other), numbers[other].values != [1] else { return false }
            let counted = words[other].upperBound..<min(words[other].upperBound + 2, tokens.count)
            return !counted.contains { MoneyWords.contains(tokens[$0]) || MeasureUnits.contains(tokens[$0].token.normalized) }
        }
    }

    private func isPlural(_ token: Int) -> Bool {
        guard tokens[token].tag == .noun else { return false }
        let word = tokens[token].token.text.lowercased()
        // An abbreviation has no lemma.
        guard let lemma = tokens[token].lemma?.lowercased() else { return word.hasSuffix("s") }
        // An action used as a noun also differs from its lemma.
        return lemma != word && !word.hasSuffix("ing")
    }

    // MARK: Numbers said together

    /// The numbers of the same range or list, which are all money or all something else.
    private func group(of index: Int) -> ClosedRange<Int> {
        var lower = index, upper = index
        while lower > numbers.startIndex, isJoined(lower - 1, to: lower) { lower -= 1 }
        while upper + 1 < numbers.endIndex, isJoined(upper, to: upper + 1) { upper += 1 }
        return lower...upper
    }

    private func isJoined(_ left: Int, to right: Int) -> Bool {
        var between = words[left].upperBound..<words[right].lowerBound
        let opening = words[left].lowerBound > 0 ? tokens[words[left].lowerBound - 1].token.normalized : ""
        if between.isEmpty {
            return text[numbers[left].range.upperBound..<numbers[right].range.lowerBound].allSatisfy { $0.isWhitespace || $0 == "," || $0 == "-" }
        }
        guard between.dropFirst().allSatisfy(isSpaced), isSpaced(between.upperBound) else { return false }
        // The currency of the left number, or what it is counted by, as in so many a week.
        if between.count > 1, CurrencyUnits.unit(for: tokens[between.lowerBound]) != nil { between = between.dropFirst() }
        if between.count == 3, tokens[between.lowerBound].tag == .determiner, tokens[between.lowerBound + 1].tag == .noun {
            between = between.dropFirst(2)
        }
        guard between.count == 1 else { return false }
        let word = tokens[between.lowerBound].token.normalized
        if word == "and" {
            return opening == "between" || left > 0 && words[left - 1].upperBound == words[left].lowerBound
        }
        guard Self.rangeWords.contains(word) else { return false }
        guard opening != "from", let low = numbers[left].values.first, let high = numbers[right].values.first else { return true }
        return low < high
    }

    /// Whether the number stands beside one that was said in thousands, in a range or in the same words.
    private func missesScale(_ index: Int) -> Bool {
        // A number that already has a second reading in thousands got it from the other one.
        guard numbers[index].values.count == 1, let value = numbers[index].values.first, value < 100, !hasCurrency(index) else {
            return false
        }
        // A word such as one can stand between them and is read as a number too.
        return (index - 2...index + 2).contains { other in
            guard other != index, numbers.indices.contains(other), let scaled = numbers[other].values.first, scaled >= 1_000,
                  Self.sameScale.contains(value * 1_000 / scaled) else {
                return false
            }
            let (left, right) = (min(index, other), max(index, other))
            return right == left + 1 && isJoined(left, to: right) || isParallel(left, to: right)
        }
    }

    /// Whether the same words introduce both numbers, as in one for this much and one for that much.
    private func isParallel(_ left: Int, to right: Int) -> Bool {
        var between = words[left].upperBound..<words[right].lowerBound
        if let first = between.first, tokens[first].tag == .conjunction { between = between.dropFirst() }
        let start = words[left].lowerBound - between.count
        guard (1...Self.maximumParallelWords).contains(between.count), start >= 0 else { return false }
        return zip(between, start..<words[left].lowerBound).allSatisfy {
            tokens[$0].token.normalized == tokens[$1].token.normalized
        }
    }

    // MARK: Where words are

    private func isSpaced(_ index: Int) -> Bool {
        guard index > tokens.startIndex, index < tokens.endIndex else { return false }
        return text[tokens[index - 1].token.range.upperBound..<tokens[index].token.range.lowerBound].allSatisfy { $0 == " " || $0 == "-" }
    }

    private func sentence(of index: Int) -> Range<Int> {
        sentences.first { $0.contains(words[index].lowerBound) } ?? words[index]
    }

    private func previousSentence(_ sentence: Range<Int>) -> Range<Int> {
        sentences.first { $0.upperBound == sentence.lowerBound } ?? sentence
    }

    private func clause(of index: Int) -> Range<Int> {
        var (lower, upper) = (words[index].lowerBound, words[index].upperBound)
        while isSpaced(lower), tokens[lower - 1].tag != .conjunction { lower -= 1 }
        while isSpaced(upper), tokens[upper].tag != .conjunction { upper += 1 }
        return lower..<upper
    }
}
