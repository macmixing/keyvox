import Foundation
import KeyVoxPronunciation

/// How the dictionary entries sound, worked out once, and the words that spell them exactly.
struct DictionarySoundIndex {
    /// Each entry in the form the text would have if it were written there.
    let entries: [DictionaryMatcher.CompiledEntry]
    /// The entries with an apostrophe inside a word, split there.
    private let splitEntries: [Int: DictionaryMatcher.CompiledEntry]
    let sounds: SoundAlikeIndex
    /// How each phrase may be said, the likeliest first.
    private let readings: [[[Phoneme]]]
    /// Each phrase's letters and digits without spaces.
    let spellings: [String]
    /// The words each phrase is written with, including those its capitals tell apart.
    private let parts: [[String]]
    /// The phrases of names that speech engines know how to write.
    private let familiar: Set<Int>
    /// The phrases of other words the lexicon has phonemes for.
    private let ordinary: Set<Int>
    private let spellingsByFirstWord: [String: [[String]]]
    /// The words of the phrases that have several.
    private let wordsOfLongPhrases: Set<String>
    private let scorer: ReplacementScorer
    private let pronouncer: WordPronouncer

    /// `entries` are the dictionary's phrases, each in all its forms.
    init(entries: [[DictionaryMatcher.CompiledEntry]], pronouncer: WordPronouncer, scorer: ReplacementScorer) {
        self.scorer = scorer
        self.pronouncer = pronouncer
        // The same phrase twice would be its own rival.
        var seen = Set<String>()
        let entries = entries.filter { forms in forms.first.map { seen.insert($0.phrase).inserted } ?? false }
        self.entries = entries.compactMap(\.first)
        splitEntries = entries.enumerated().reduce(into: [:]) { splitEntries, forms in
            splitEntries[forms.offset] = forms.element.first { $0.apostropheForm == .split }
        }
        let phrases = self.entries.map(\.phrase)
        spellings = phrases.map {
            DictionaryTextNormalization.normalizedPhrase($0).replacingOccurrences(of: " ", with: "")
        }
        parts = phrases.map(WordPronouncer.writtenParts(ofPhrase:))
        let words = self.entries.map { $0.normalizedPhrase.split(separator: " ").map(String.init) }
        let familiar = Set(words.indices.filter { words[$0].allSatisfy(FamiliarNames.contains) })
        self.familiar = familiar
        ordinary = Set(words.indices.filter { phrase in
            !familiar.contains(phrase) && words[phrase].allSatisfy { pronouncer.listedPhonemes(for: $0) != nil }
        })
        readings = phrases.map { phrase in
            pronouncer.readings(ofPhrase: phrase).filter { $0.count >= SoundMatchPolicy.minimumPhonemes }
        }
        sounds = SoundAlikeIndex(readingsByPhrase: readings)
        wordsOfLongPhrases = Set(parts.filter { $0.count > 1 }.joined())
        spellingsByFirstWord = entries.joined().flatMap(\.matchingNormalizedPhrases).reduce(into: [:]) { spellings, phrase in
            let words = phrase.split(separator: " ").map(String.init)
            guard let first = words.first else { return }
            spellings[first, default: []].append(words)
            if words.count > 1 { spellings[words.joined(), default: []].append([words.joined()]) }
        }
    }

    /// How many words from `start` spell an entry, or its plural or possessive, or 0.
    func exactWordCount(at start: Int, in words: [String]) -> Int {
        forms(of: words[start]).reduce(0) { longest, first in
            (spellingsByFirstWord[first] ?? []).reduce(longest) { longest, spelling in
                let end = start + spelling.count
                guard spelling.count > longest, end <= words.count,
                      first == words[start] || spelling.count == 1,
                      words[start..<(end - 1)].elementsEqual(spelling.dropLast()),
                      forms(of: words[end - 1]).contains(spelling[spelling.count - 1]) else { return longest }
                return spelling.count
            }
        }
    }

    /// The form of a phrase that `wordCount` known words would have to be written like. Words the lexicon knows
    /// were said as themselves, so they need the same evidence for an apostrophe as in the other rules.
    func entry(_ phrase: Int, saidAsKnownWords wordCount: Int) -> DictionaryMatcher.CompiledEntry {
        splitEntries[phrase].flatMap { $0.tokens.count == wordCount ? $0 : nil } ?? entries[phrase]
    }

    func longWord(of phrase: Int) -> LongWord {
        LongWord(spellings[phrase], readings: readings[phrase])
    }

    func longWord(heard spelling: String, phonemes: [Phoneme]) -> LongWord {
        LongWord(spelling, phonemes: phonemes, readings: pronouncer.readings(ofPhrase: spelling))
    }

    /// Whether a phrase is an abbreviation, whose letters are said one by one.
    func isSpelled(_ phrase: Int) -> Bool {
        WordPronouncer.isAbbreviation(phrase: entries[phrase].phrase)
    }

    func isFamiliar(_ phrase: Int) -> Bool { familiar.contains(phrase) }

    func isOrdinary(_ phrase: Int) -> Bool { ordinary.contains(phrase) }

    /// Whether letters alone tell how a phrase of one word is said, as far as the lexicon knows.
    func isSpelledAsItSounds(_ phrase: Int) -> Bool {
        pronouncer.isSpelledAsItSounds(spellings[phrase])
    }

    func letterSimilarity(of heard: String, to phrase: Int) -> Double {
        scorer.similarity(lhs: heard, rhs: spellings[phrase])
    }

    /// Whether a phrase is written with `word` among others.
    func isPart(_ word: SoundMatchWord, of phrase: Int) -> Bool {
        parts[phrase].contains(word.normalized)
    }

    /// The phrase spelled most like `heard`, or nil when several are.
    func closestSpelling(to heard: String, among candidates: [SoundAlikeIndex.Candidate]) -> SoundAlikeIndex.Candidate? {
        guard candidates.count > 1 else { return candidates.first }
        let similarities = candidates.map { scorer.similarity(lhs: heard, rhs: spellings[$0.phrase]) }
        let closest = similarities.max()
        guard similarities.count(where: { $0 == closest }) == 1 else { return nil }
        return similarities.firstIndex { $0 == closest }.map { candidates[$0] }
    }

    /// How many of the words are also in a phrase of several words, whichever it is.
    func countOfEntryWords(in words: [SoundMatchWord]) -> Int {
        words.count { wordsOfLongPhrases.contains($0.normalized) }
    }

    /// The words and the parts of a phrase left between those that spell its first and its last parts.
    func rest(
        of phrase: Int,
        in words: ArraySlice<SoundMatchWord>
    ) -> (words: ArraySlice<SoundMatchWord>, partCount: Int) {
        let parts = parts[phrase]
        var rest = words
        let first = Self.longestMatch(words.map { [$0.normalized] }, parts) { $0 + $1 }
        rest = rest.dropFirst(first.words)
        let last = Self.longestMatch(
            rest.reversed().enumerated().map { $0 == 0 ? forms(of: $1.normalized) : [$1.normalized] },
            parts.dropFirst(first.parts).reversed()
        ) { $1 + $0 }
        return (rest.dropLast(last.words), parts.count - first.parts - last.parts)
    }

    /// How many words from the first one on spell how many of the parts.
    private static func longestMatch(
        _ words: [[String]],
        _ parts: [String],
        join: (String, String) -> String
    ) -> (words: Int, parts: Int) {
        var longest = (words: 0, parts: 0)
        var spellings = [""]
        for (wordCount, forms) in words.enumerated() {
            spellings = spellings.flatMap { spelling in forms.map { join(spelling, $0) } }
            var written = ""
            for (partCount, part) in parts.enumerated() {
                written = join(written, part)
                if spellings.contains(written) { longest = (wordCount + 1, partCount + 1) }
            }
        }
        return longest
    }

    private func forms(of word: String) -> [String] {
        [word] + WordEnding.stems(of: word)
    }
}
