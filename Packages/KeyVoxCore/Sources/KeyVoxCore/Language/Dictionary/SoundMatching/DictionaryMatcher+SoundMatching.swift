import Foundation
import KeyVoxLinguistics
import KeyVoxPronunciation

extension DictionaryMatcher {
    /// How a text sounds, or nil when no entry may be found in it by its sound.
    func soundMatchText(of tokens: [Token], in text: String, isPart: Bool = false) -> SoundMatchText? {
        guard let scope = isPart && isInEnglish == true ? .anyWords : soundMatchScope(of: tokens) else { return nil }
        var reader = SoundMatchWordReader(text: text, lexicon: lexicon, pronouncer: pronouncer)
        return SoundMatchText(words: reader.words(from: tokens), scope: scope)
    }

    /// Corrections for words that sound like an entry, from the words the other rules left alone.
    func proposeSoundReplacements(
        _ sounds: SoundMatchText,
        tokens: [Token],
        text: String,
        selected: [ProposedReplacement]
    ) -> [ProposedReplacement] {
        guard let soundIndex else { return [] }
        let isFree = freeWords(tokens: tokens, words: sounds.words, selected: selected, soundIndex: soundIndex)
        let proposed = windows(of: sounds, isFree: isFree).compactMap { positions, window, isPartOfName -> ProposedReplacement? in
            guard !isPartOfName else { return nil }
            return window.match(in: soundIndex).flatMap { proposal($0, at: positions, of: sounds, tokens: tokens, text: text) }
        }
        guard sounds.scope == .knownText else { return proposed }
        return proposed.filter { replacement in
            sounds.words.indices.allSatisfy {
                replacement.tokenStart..<replacement.tokenEndExclusive ~= $0 || sounds.words[$0].isKnown
            }
        }
    }

    /// The change that writes an entry at the words that sound like it, or nil where the text speaks against it.
    func proposal(
        _ match: SoundWindow.Match,
        at positions: Range<Int>,
        of sounds: SoundMatchText,
        tokens: [Token],
        text: String
    ) -> ProposedReplacement? {
        // The word behind the match keeps its determiner, whose sound an unknown name may have ended with.
        let keepsLast = endsWithDeterminerOfNextWord(positions, tokens: tokens, text: text)
            && match.entry.tokens.last != tokens[positions].last?.normalized
        let positions = keepsLast ? positions.dropLast() : positions
        guard !keepsLast || sounds.words[positions].contains(where: { $0.standing == .unknown }) else { return nil }
        guard hasWrittenSymbolEvidence(for: match.entry, window: positions, tokens: tokens, text: text),
              let replacement = proposedReplacement(
                  entry: match.entry,
                  inflected: match.replacement,
                  window: positions,
                  tokens: tokens,
                  text: text,
                  score: match.score
              ),
              !crossesSentenceEnd(replacement, tokens: tokens, text: text) else { return nil }
        return replacement
    }

    /// Every run of free words that may be one entry, and whether it is part of a longer name.
    func windows(
        of sounds: SoundMatchText,
        isFree: [Bool]
    ) -> [(positions: Range<Int>, window: SoundWindow, isPartOfName: Bool)] {
        let words = sounds.words
        let ampersand = pronouncer.ampersand
        var windows: [(positions: Range<Int>, window: SoundWindow, isPartOfName: Bool)] = []
        for start in words.indices where isFree[start] {
            var window = SoundWindow()
            for end in start..<min(words.count, start + SoundMatchPolicy.maximumWords) {
                let word = words[end]
                guard isFree[end], end == start || word.link != .apart else { break }
                window.append(word, ampersand: word.link == .joinedByAmpersand && end > start ? ampersand : [])
                let isCutFromHyphen = words[start].link == .hyphenated
                    || end + 1 < words.count && words[end + 1].link == .hyphenated
                // Words that say something by themselves belong to the other half of a hyphenated word.
                guard !isCutFromHyphen || !words[start...end].allSatisfy(\.isMeant) else { continue }
                windows.append((start..<(end + 1), window, isPartOfName(start...end, in: words)))
            }
        }
        return windows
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

    /// The pronunciations are English, so only English text may change, or nil for any other. An
    /// entry said alone leaves no everyday words to tell the language by, so the language the speech
    /// engine heard decides for it.
    private func soundMatchScope(of tokens: [Token]) -> SoundMatchText.Scope? {
        let isEnglish = isInEnglish
        guard isEnglish != false else { return nil }
        let everyday = tokens.count {
            lexicon.isCommonWord($0.normalized) || SoundMatchWordReader.isGreeting($0.normalized)
        }
        if Double(everyday) >= SoundMatchPolicy.minimumEverydayShare * Double(tokens.count) { return .anyWords }
        return isEnglish == true && tokens.count <= SoundMatchPolicy.maximumWords ? .knownText : nil
    }

    /// Nil when the speech engine did not tell.
    private var isInEnglish: Bool? {
        TextLinguistics.processingLanguageCode.map { Locale(identifier: $0).language.languageCode == .english }
    }

    /// The words that may change: they do not spell an entry already, and no other rule corrects them
    /// here or elsewhere in the text, where it weighed the words around them.
    func freeWords(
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
