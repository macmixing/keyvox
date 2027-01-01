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
        return windows(of: words, isFree: isFree, scope: scope).compactMap { positions, window, isCutFromName in
            // A name written with the words beside it is somebody's own, however the entry is spelled.
            guard !isCutFromName else { return nil }
            return window.match(in: soundIndex).flatMap { proposal($0, at: positions, of: tokens, in: text) }
        }
    }

    /// The change that writes an entry at the words that sound like it, or nil where the text speaks against it.
    func proposal(
        _ match: SoundWindow.Match,
        at positions: Range<Int>,
        of tokens: [Token],
        in text: String
    ) -> ProposedReplacement? {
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

    /// Every run of free words that may be one entry, and whether it is a known word of a longer name.
    func windows(
        of words: [SoundMatchWord],
        isFree: [Bool],
        scope: SoundMatchScope
    ) -> [(positions: Range<Int>, window: SoundWindow, isCutFromName: Bool)] {
        let ampersand = pronouncer.ampersand
        var windows: [(positions: Range<Int>, window: SoundWindow, isCutFromName: Bool)] = []
        for start in words.indices where isFree[start] {
            var window = SoundWindow()
            for end in start..<min(words.count, start + SoundMatchPolicy.maximumWords) {
                let word = words[end]
                guard isFree[end], end == start || word.link != .apart else { break }
                window.append(word, ampersand: word.link == .joinedByAmpersand && end > start ? ampersand : [])
                let isCutFromName = start == end && word.standing != .unknown
                    && (word.continuesName || end + 1 < words.count && words[end + 1].continuesName)
                let isCutFromHyphen = words[start].link == .hyphenated
                    || end + 1 < words.count && words[end + 1].link == .hyphenated
                // Words that say something by themselves belong to the other half of a hyphenated word.
                guard !isCutFromHyphen || !words[start...end].allSatisfy(\.isMeant) else { continue }
                windows.append((start..<(end + 1), window, isCutFromName))
            }
        }
        return scope == .wholeText ? windows.filter { $0.positions.count == words.count } : windows
    }

    enum SoundMatchScope {
        case anyWords
        /// Only a match of all the words.
        case wholeText
    }

    /// The pronunciations are English, so only English text may change, or nil for any other. An
    /// entry said alone leaves no everyday words to tell the language by, so the language the speech
    /// engine heard decides for it.
    func soundMatchScope(of tokens: [Token]) -> SoundMatchScope? {
        let isEnglish = TextLinguistics.processingLanguageCode
            .map { Locale(identifier: $0).language.languageCode == .english }
        guard isEnglish != false else { return nil }
        let everyday = tokens.count { lexicon.isCommonWord($0.normalized) }
        if Double(everyday) >= SoundMatchPolicy.minimumEverydayShare * Double(tokens.count) { return .anyWords }
        return isEnglish == true && tokens.count <= SoundMatchPolicy.maximumWords ? .wholeText : nil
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
