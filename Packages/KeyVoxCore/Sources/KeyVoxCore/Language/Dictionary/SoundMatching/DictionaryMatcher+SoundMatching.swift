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
            var heard = SoundWindow()
            for end in start..<min(words.count, start + SoundMatchPolicy.maximumWords) {
                let word = words[end]
                guard isFree[end], end == start || word.link != .apart else { break }
                heard.append(word, ampersand: word.link == .joinedByAmpersand && end > start ? ampersand : [])
                guard !isPartOfName(start...end, in: words) else { continue }
                let isCutFromHyphen = words[start].link == .hyphenated
                    || end + 1 < words.count && words[end + 1].link == .hyphenated
                // Words that say something by themselves belong to the other half of a hyphenated word.
                guard !isCutFromHyphen || !words[start...end].allSatisfy(\.isMeant),
                      let match = heard.match(in: soundIndex) else { continue }
                // The word behind the match keeps its determiner, whose sound an unknown name may have ended with.
                let keepsLast = endsWithDeterminerOfNextWord(start..<(end + 1), tokens: tokens, text: text)
                    && match.entry.tokens.last != word.normalized
                let window = start..<(keepsLast ? end : end + 1)
                guard !keepsLast || words[window].contains(where: { $0.standing == .unknown }) else { continue }
                guard hasWrittenSymbolEvidence(for: match.entry, window: window, tokens: tokens, text: text),
                      let replacement = proposedReplacement(
                          entry: match.entry,
                          inflected: match.replacement,
                          window: window,
                          tokens: tokens,
                          text: text,
                          score: match.score
                      ),
                      !crossesSentenceEnd(replacement, tokens: tokens, text: text) else { continue }
                proposed.append(replacement)
            }
        }
        guard scope == .knownText else { return proposed }
        return proposed.filter { replacement in
            words.indices.allSatisfy {
                replacement.tokenStart..<replacement.tokenEndExclusive ~= $0 || words[$0].isKnown
            }
        }
    }

    /// Whether the only word that names something is written with the names beside it, which makes it somebody's own
    /// however the entry is spelled. An engine may have heard a word wrong that nobody knows.
    private func isPartOfName(_ window: ClosedRange<Int>, in words: [SoundMatchWord]) -> Bool {
        let naming = window.filter { window.count == 1 || !words[$0].isFunctionWord }
        guard naming.count == 1, words[naming[0]].standing != .unknown else { return false }
        let next = naming[0] + 1
        return words[naming[0]].continuesName
            || next < words.count && (words[next].continuesName || words[next].specifiesName)
    }

    private enum SoundMatchScope {
        case anyWords
        /// Only a match that leaves no word behind that the lexicon lacks.
        case knownText
    }

    /// The pronunciations are English, so only English text may change, or nil for any other. An
    /// entry said alone leaves no everyday words to tell the language by, so the language the speech
    /// engine heard decides for it.
    private func soundMatchScope(of tokens: [Token]) -> SoundMatchScope? {
        let isEnglish = TextLinguistics.processingLanguageCode
            .map { Locale(identifier: $0).language.languageCode == .english }
        guard isEnglish != false else { return nil }
        let everyday = tokens.count {
            lexicon.isCommonWord($0.normalized) || SoundMatchWordReader.isGreeting($0.normalized)
        }
        if Double(everyday) >= SoundMatchPolicy.minimumEverydayShare * Double(tokens.count) { return .anyWords }
        return isEnglish == true && tokens.count <= SoundMatchPolicy.maximumWords ? .knownText : nil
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
