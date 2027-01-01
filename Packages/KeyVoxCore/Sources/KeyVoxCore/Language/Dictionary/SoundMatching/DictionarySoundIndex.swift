import KeyVoxPronunciation

/// How the dictionary entries sound, worked out once, and the words that spell them exactly.
struct DictionarySoundIndex {
    let phrases: [String]
    let sounds: SoundAlikeIndex
    /// Each phrase's letters and digits without spaces.
    let spellings: [String]
    /// The words each phrase is written with, including those its capitals tell apart.
    private let parts: [[String]]
    private let spellingsByFirstWord: [String: [[String]]]
    /// The words of the phrases that have several.
    private let wordsOfLongPhrases: Set<String>
    private let scorer: ReplacementScorer

    init(phrases: [String], pronouncer: WordPronouncer, scorer: ReplacementScorer) {
        self.scorer = scorer
        // The same phrase twice would be its own rival.
        var seen = Set<String>()
        let phrases = phrases.filter { seen.insert($0).inserted }
        self.phrases = phrases
        let words = phrases.map {
            DictionaryTextNormalization.normalizedPhrase($0).split(separator: " ").map(String.init)
        }
        spellings = words.map { $0.joined() }
        parts = phrases.map(WordPronouncer.writtenParts(ofPhrase:))
        sounds = SoundAlikeIndex(readingsByPhrase: phrases.map { phrase in
            pronouncer.readings(ofPhrase: phrase).filter { $0.count >= SoundMatchPolicy.minimumPhonemes }
        })
        wordsOfLongPhrases = Set(parts.filter { $0.count > 1 }.joined())
        spellingsByFirstWord = words.reduce(into: [:]) { spellings, words in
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

    /// Whether a phrase is written only in capitals, as an abbreviation is.
    func isSpelled(_ phrase: Int) -> Bool {
        phrases[phrase].contains(where: \.isUppercase) && !phrases[phrase].contains(where: \.isLowercase)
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
