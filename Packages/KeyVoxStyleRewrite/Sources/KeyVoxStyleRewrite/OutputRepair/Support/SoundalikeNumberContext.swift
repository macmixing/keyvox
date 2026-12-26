import Foundation
import KeyVoxLinguistics

/// Whether a number belongs where another word was dictated. A number never explains itself: it is only accepted
/// where the dictated word does not fit, judged by the words around it.
final class SoundalikeNumberContext {
    private static let rangeWords: Set<String> = ["or", "to"]
    /// Words that never stand for something on their own, so a noun or a number has to follow.
    private static let dependentDeterminers: Set<String> = ["the", "every", "my", "our"]
    /// Prepositions that need an object, which another preposition cannot start.
    private static let objectPrepositions: Set<String> = ["of", "with", "from", "at", "for"]
    /// Words that can leave a preposition without an object after it.
    private static let relativeWords: Set<String> = ["what", "who", "whom", "whose", "which", "where", "that"]

    private let dictatedText: String
    private let writtenText: String
    /// Written words that were dictated the same way.
    private let sharedIndices: Set<Int>
    private lazy var dictated = RepairTokenization.taggedTokens(in: dictatedText)
    private lazy var written = RepairTokenization.taggedTokens(in: writtenText)

    init(dictatedText: String, writtenText: String, sharedIndices: Set<Int>) {
        self.dictatedText = dictatedText
        self.writtenText = writtenText
        self.sharedIndices = sharedIndices
    }

    func fitsNumber(at writtenIndex: Int, heardAs dictatedIndex: Int) -> Bool {
        let heard = dictated[dictatedIndex]
        let isVerbForm = isVerbForm(heard.token)
        if joinsNumber(writtenIndex, heardAs: heard.token) || isCountedOf(writtenIndex, isVerbForm: isVerbForm) { return true }
        if isVerbForm { return followsDependentDeterminer(writtenIndex) }
        guard let next = neighbor(writtenIndex, 1), isPlural(next) else { return false }
        let previous = neighbor(writtenIndex, -1)
        switch heard.tag {
        case .adverb:
            // After a finished statement the adverb belongs to it, and the noun can address someone.
            return ![.noun, .pronoun, .adverb].contains(previous?.tag)
        case .preposition:
            return previous.map { Self.objectPrepositions.contains($0.token.normalized) } == true && !followsRelativeClause(writtenIndex)
        default:
            return false
        }
    }

    // MARK: Signals

    private func joinsNumber(_ index: Int, heardAs heard: RepairWordToken) -> Bool {
        guard let joining = neighbor(index, 1)?.token, Self.rangeWords.contains(joining.normalized), isDictatedNumber(index, 2) else {
            return false
        }
        // The same sound twice in a row is more likely a repeated word.
        return NumberSoundalikes.numberWord(soundingLike: joining) != NumberSoundalikes.numberWord(soundingLike: heard)
    }

    private func isCountedOf(_ index: Int, isVerbForm: Bool) -> Bool {
        guard neighbor(index, 1)?.token.normalized == "of", let whole = neighbor(index, 2) else { return false }
        return isDictatedNumber(index, 2)
            || !isVerbForm && (whole.tag == .pronoun || Self.dependentDeterminers.contains(whole.token.normalized))
    }

    private func followsDependentDeterminer(_ index: Int) -> Bool {
        guard let previous = neighbor(index, -1) else { return false }
        if Self.dependentDeterminers.contains(previous.token.normalized) { return true }
        // An adjective can stand for a person who does something, but not as the object of a preposition.
        guard previous.tag == .adjective,
              let determiner = neighbor(index, -2)?.token.normalized, Self.dependentDeterminers.contains(determiner),
              let preposition = neighbor(index, -3)?.token.normalized else {
            return false
        }
        return preposition == "to" || Self.objectPrepositions.contains(preposition)
    }

    /// Whether a clause that describes a noun came before, since its preposition can end without an object.
    private func followsRelativeClause(_ index: Int) -> Bool {
        let before = written[..<index]
        return before.contains { Self.relativeWords.contains($0.token.normalized) }
            || zip(before.indices, before).contains { position, word in
                word.tag == .pronoun && [.noun, .number].contains(neighbor(position, -1)?.tag)
            }
    }

    /// Whether the word is an inflected verb, which cannot name anything.
    private func isVerbForm(_ token: RepairWordToken) -> Bool {
        let probe = RepairTokenization.taggedTokens(in: "They \(token.text.lowercased()) it.")
        guard probe.count == 3, probe[1].tag == .verb, let lemma = probe[1].lemma else { return false }
        return lemma.lowercased() != token.normalized
    }

    private func isPlural(_ word: RepairTaggedToken) -> Bool {
        word.tag == .noun && word.lemma.map { !$0.isEmpty && $0.lowercased() != word.token.text.lowercased() } == true
    }

    private func isDictatedNumber(_ index: Int, _ offset: Int) -> Bool {
        neighbor(index, offset).map { RepairNumberParsing.mayBeNumber($0.token) } == true && sharedIndices.contains(index + offset)
    }

    /// The word at a distance, as long as only spaces separate it.
    private func neighbor(_ index: Int, _ offset: Int) -> RepairTaggedToken? {
        let other = index + offset
        guard written.indices.contains(other) else { return nil }
        let span = min(index, other)..<max(index, other)
        let isSpaced = span.allSatisfy {
            writtenText[written[$0].token.range.upperBound..<written[$0 + 1].token.range.lowerBound].allSatisfy(\.isWhitespace)
        }
        return isSpaced ? written[other] : nil
    }
}
