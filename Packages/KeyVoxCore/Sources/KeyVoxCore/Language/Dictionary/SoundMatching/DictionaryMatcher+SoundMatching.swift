import Foundation
import KeyVoxLinguistics
import KeyVoxPronunciation

extension DictionaryMatcher {
    /// Corrections for words that sound like an entry, from the words the other rules left alone.
    func proposeSoundReplacements(
        tokens: [Token],
        text: String,
        selected: [ProposedReplacement]
    ) -> [ProposedReplacement] {
        guard let soundIndex, let scope = soundMatchScope(of: tokens) else { return [] }
        var reader = SoundMatchWordReader(text: text, lexicon: lexicon, pronouncer: pronouncer)
        let words = reader.words(from: tokens)
        let isFree = freeWords(tokens: tokens, words: words, selected: selected, soundIndex: soundIndex)
        let ampersand = pronouncer.ampersand

        var proposed: [ProposedReplacement] = []
        for start in words.indices where isFree[start] {
            var window = SoundWindow()
            for end in start..<min(words.count, start + SoundMatchPolicy.maximumWords) {
                let word = words[end]
                guard isFree[end], end == start || word.link != .apart else { break }
                window.append(word, ampersand: word.link == .joinedByAmpersand && end > start ? ampersand : [])
                let isCutFromHyphen = words[start].link == .hyphenated
                    || end + 1 < words.count && words[end + 1].link == .hyphenated
                // Words that say something by themselves belong to the other half of a hyphenated word.
                guard !isCutFromHyphen || !words[start...end].allSatisfy(\.isMeant),
                      let match = window.match(in: soundIndex) else { continue }
                guard hasWrittenSymbolEvidence(for: match.entry, window: start..<(end + 1), tokens: tokens, text: text),
                      let replacement = proposedReplacement(
                          entry: match.entry,
                          inflected: match.replacement,
                          window: start..<(end + 1),
                          tokens: tokens,
                          text: text,
                          score: match.score
                      ),
                      !repeatsPossessive(replacement, tokens: tokens, text: text),
                      !crossesSentenceEnd(replacement, tokens: tokens, text: text) else { continue }
                proposed.append(replacement)
            }
        }
        return scope == .wholeText ? proposed.filter { $0.tokenEndExclusive - $0.tokenStart == tokens.count } : proposed
    }

    /// Whether the entry is a possessive and the text has the ending behind the words, after a typographic apostrophe.
    private func repeatsPossessive(_ proposal: ProposedReplacement, tokens: [Token], text: String) -> Bool {
        let next = proposal.tokenEndExclusive
        guard next < tokens.count, WordEnding.isPossessive(proposal.replacement) else { return false }
        return WordEnding.isPossessive(textBetweenTokens(before: next, tokens: tokens, text: text) + tokens[next].normalized)
    }

    private enum SoundMatchScope {
        case anyWords
        /// Only a match of all the words.
        case wholeText
    }

    /// The pronunciations are English, so only English text may change, or nil for any other. An
    /// entry said alone leaves no everyday words to tell the language by, so the language the speech
    /// engine heard decides for it.
    private func soundMatchScope(of tokens: [Token]) -> SoundMatchScope? {
        let isEnglish = TextLinguistics.processingLanguageCode
            .map { Locale(identifier: $0).language.languageCode == .english }
        guard isEnglish != false else { return nil }
        let everyday = tokens.count { lexicon.isCommonWord($0.normalized) }
        if Double(everyday) >= SoundMatchPolicy.minimumEverydayShare * Double(tokens.count) { return .anyWords }
        return isEnglish == true && tokens.count <= SoundMatchPolicy.maximumWords ? .wholeText : nil
    }

    /// The words that may change: they do not spell an entry already, and no other rule corrects them
    /// here or elsewhere in the text, where it weighed the words around them.
    private func freeWords(
        tokens: [Token],
        words: [SoundMatchWord],
        selected: [ProposedReplacement],
        soundIndex: DictionarySoundIndex
    ) -> [Bool] {
        var isFree = words.map(\.takesPart)
        for replacement in selected {
            for position in replacement.tokenStart..<replacement.tokenEndExclusive { isFree[position] = false }
        }
        let normalized = tokens.map(\.normalized)
        let decided = Set(selected.filter { $0.tokenEndExclusive - $0.tokenStart == 1 }.map { normalized[$0.tokenStart] })
        for position in tokens.indices where decided.contains(normalized[position]) { isFree[position] = false }
        for start in tokens.indices {
            for position in start..<(start + soundIndex.exactWordCount(at: start, in: normalized)) {
                isFree[position] = false
            }
        }
        return isFree
    }
}
