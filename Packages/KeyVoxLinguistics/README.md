# KeyVoxLinguistics

Engine-owned linguistic results: original UTF-16 word ranges, grammatical roles,
lemmas and ordinary-word/name identity. Providers report which requested features
their resolved language supports. A missing classification is not manufactured
from capitalization, suffixes or a bundled vocabulary.

Apple's adapter retains its word tokenizer, lexical/name/lemma analysis and
named-phrase grouping. The portable analyzer looks up lemmas in the WordNet files
its host supplies and leaves out a word they do not list. Core consumes these semantic values without importing
NaturalLanguage. The postprocessor owns its selected analyzer for its lifetime and
restores that context on its processing queue, including dictionary indexing.
Independent hosts can supply a `LinguisticAnalyzing` implementation; language and
model selection belong to that implementation and its caller.

`NumberMeaning` reads those roles and lemmas to tell whether a number is the value
of something, such as a measurement, or may be a clock time. Its word lists come
from WordNet's own categories and definitions.

## English pronunciation

`KeyVoxPronunciation` is a separate library product. `PronunciationLexicon`
loads the English signatures, the common-word list and the words without a
signature. The signatures stay in the mapped file, indexed by word, as long as
every line is a normalized word, a tab and a signature; any other file is parsed
into memory. `PhoneticEncoder` uses the
same token normalization and number spellings as Core’s dictionary matcher.
`WordPronouncer` gives the phonemes of any written word, from the lexicon or from
`LetterSoundRules`, and the likely readings of a dictionary entry. `SoundAlikeIndex`
finds which of many phrases sounds most like something heard, and `SoundDifference`
says where two pronunciations differ.
`hashed-words-v1.tsv` holds offensive words the files do not spell out, as hashes with
hidden pronunciations. Lookups answer for them as for any other word, and they count as well known.
Clients of the analyzer product alone do not bundle the pronunciation data.

[Resources/Pronunciation](Sources/KeyVoxPronunciation/Resources/Pronunciation)
contains `lexicon-v1.tsv`, `common-words-v1.txt`, `other-words-v1.txt`, `known-words-v1.txt`,
`hashed-words-v1.tsv`, `letter-sounds-v1.tsv`, both lockfiles and the
[attributions and upstream notices](Sources/KeyVoxPronunciation/Resources/Pronunciation/LICENSES.md).
`KeyVoxPronunciationResources` exposes the attributions and source record.
SwiftPM hosts use the module bundle automatically. Other hosts configure its
bundle URL before the first lookup.

## Analyzer status

- Apple: FUNCTIONAL, with system analysis and Core regression coverage.
- Without NaturalLanguage, `UnicodeLinguisticAnalyzer` returns word tokens and
  reports only word boundaries when requested. It provides no grammatical roles,
  lemmas or named-entity classifications.
- The analyzer does not depend on the pronunciation lexicon. Its implementation
  is original KeyVox code under the repository's MIT license.
- Windows/Linux: the protocol and result types have no Apple types. They can use
  the same future portable provider or a platform provider without engine changes.

Package coverage compares Apple lexical/lemma results and UTF-16 offset lookups
against system analysis of locale-generated text. Core also verifies provider
ownership across synchronous and asynchronous processing.
