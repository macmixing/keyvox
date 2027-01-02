# Changelog

All notable changes to `KeyVoxLinguistics` will be documented in this file.

The format loosely follows Keep a Changelog and the package uses semantic versioning for shared linguistic-analysis behavior within the KeyVox monorepo.

---

## [1.4.0] - 2027-01-01

The common words are now the ones English uses most. The pronunciation lexicon spells out far fewer offensive words, and lookups still answer for them. Words without a pronunciation can now be pronounced from their letters. Words with letters like ß and œ normalize to their plain spelling.

### Includes

- Replaced the common words with the smallest size level of SCOWL 1. The earlier list took every few words of an alphabetical dictionary, so it held rare words and missed many of the most used ones.
- Took 144 more words out of the lexicon, most of them slurs, and added `hashed-words-v1.tsv`, which holds every word taken out as a hash with a hidden pronunciation. Lookups answer for them as for any other word.
- Added the words of SCOWL 1's larger size levels that the lexicon lacks, such as British spellings, and `PronunciationLexicon.isListedWord(_:)`, which knows them. They stay in the mapped file, and every pronunciation lookup answers as before.
- Added the words of SCOWL 1's middle size levels that the lexicon has no phonemes for and `PronunciationLexicon.isWellKnownWord(_:)`, which also knows the hashed words. They stay in the mapped file.
- Added `SoundDifference`, which sets two pronunciations side by side, sound by sound.
- Added `NameTitles`, the titles, relatives, and days of the week that stand before a name, from WordNet by `Tools/Models/wordnet-3.0/write_name_titles.py`.
- Added `RegionNames`, the countries, states, provinces, counties, and islands that tell which place a name before them means, from WordNet by `Tools/Models/wordnet-3.0/write_region_names.py`.
- Added `FirstNames`, common first names from the 1990 United States census by `Tools/FirstNames/write_first_names.py`, and titles of aristocrats, which are mostly first names today.
- Added `PhoneticEncoder.consonantCount(inScoringSignature:)`.
- Added `WordPronouncer`, which gives the phonemes of a written word, the likely readings of a dictionary entry, and whether a word is spelled the way it sounds, and `WordEnding` for plurals, possessives, and the verbs a word is a form of.
- Added `LetterSoundRules`, learned from the bundled pronunciations by `Tools/Pronunciation/train_letter_sounds.py`, and recorded the rule file in the source lock and the attributions.
- Added `SoundAlikeIndex`, which finds the phrases that sound most like something heard by comparing several at once, and faster still where the runner-up does not matter, and `SpokenConsonants`, which compares words by their consonants and tells how many of them differ.
- `DictionaryTextNormalization` spells out letters Unicode has no decomposition for, such as ß, œ, ø, and ł, and reads typographic apostrophes as straight ones.
- Added `DictionaryTextNormalization.duplicateEntryKey`, which tells saved entries apart as normalization did before.
- Bundled the SCOWL 1 notice and recorded its release in the source and license locks.

### Notes

- `1.4.0` adds public API; existing callers work unchanged.

---

## [1.3.0] - 2026-12-27

The portable analyzer now gives the base forms of words, as the Apple analyzer does, and hosts can tell the value of something from a clock time. The English pronunciation lexicon loads about 60 times faster on first use and holds about 39 MB less memory. Every lookup returns what it did before.

### Includes

- Added `PronunciationTable`, which indexes the mapped lexicon file by word and keeps only line offsets in memory. A file with a line that is not already in lookup form is parsed as before.
- `DictionaryTextNormalization.normalizedToken` returns a token that is already normalized as it is, which also speeds up loading the common words.
- Added coverage for repeated words, partial matches, files that need parsing, incomplete or missing files, and every bundled pronunciation.
- Read the base forms of nouns and verbs from WordNet's irregular forms and the word endings its own lookup takes off.
- Added `NumberMeaning`, which reads from the roles and base forms around a number whether it is the value of something. It uses lists of nouns with a value, units, and verbs that set a value, chosen by the definitions and categories of WordNet 3.0.
- Added `RelativeDayNames`, the system's words for the days around a date and for the time on them.
- Reported lemmas as available when the host supplies the WordNet files. Without them, nothing changes.

### Notes

- `1.3.0` adds lemmas to the portable analyzer and new public API; existing callers work unchanged.

---

## [1.2.0] - 2026-12-20

English pronunciation now lives here as its own library product, `KeyVoxPronunciation`, instead of inside KeyVoxCore.

### Includes

- Added the `KeyVoxPronunciation` product, with the pronunciation lexicon, phonetic encoder, numeric spellings, and token normalization that were part of KeyVoxCore. Hosts that use only the `KeyVoxLinguistics` product do not bundle the pronunciation data.
- Added `KeyVoxPronunciationResources`, which exposes the pronunciation attributions and source record and lets hosts without SwiftPM bundles set the resource bundle.
- Filtered both pronunciation word lists with the typing models' pinned English exclusion list, which removes 98 lexicon rows and 6 common-word rows. A word missing from the lexicon still gets a pronunciation computed from its spelling.
- Moved the phonetic encoder tests here and added coverage for the bundled pronunciation entries, notices, and source record.

### Notes

- `1.2.0` adds public API (`KeyVoxPronunciation`); existing `KeyVoxLinguistics` callers work unchanged.

---

## [1.1.0] - 2026-11-24

The words spelled only with capitals are bundled per language, so the keyboard reads the list of the language it types in.

### Includes

- Added `CapitalizedSpellings(languageCode:)`, which loads the bundled `capitalized_spellings_<language>.txt`.
- The English list is now `capitalized_spellings_en.txt`; `CapitalizedSpellings()` still loads it, for dictation's continuation casing. It leaves out the 6 words English's predictive dictionary leaves out (18,138 words).
- Adds Spanish's list, `capitalized_spellings_es.txt`: the 2,955 names and other words the Spanish vocabulary spells only with capitals, such as "España", "México", and "José", built by `Tools/KeyVoxLanguageModel`.
- Bundled German's list, `capitalized_spellings_de.txt`, built by `Tools/KeyVoxLanguageModel` from AOSP LatinIME's German word list and Wikidata Lexemes: German nouns and names, which the keyboard writes with their capitals ("haus" gives "Haus", as Apple's German keyboard corrects it at space); words also written in lowercase, such as "leben", are left out, and so are the 4 words Multilingual HateCheck's German slurs match, as German's dictionary leaves them out (152,968 words).
- Added the French list, `capitalized_spellings_fr.txt` (19,021 spellings, such as Paris, Écosse, and iPhone), built by `Tools/KeyVoxLanguageModel`; French writes days, months, and language names in lowercase, so they are not in it.

### Notes

- `1.1.0` adds public API (`CapitalizedSpellings(languageCode:)`); existing callers work unchanged.

---

## [1.0.2] - 2026-11-11

A shared list of phrases that introduce examples, so dictation can tell when a spoken colon follows one.

### Includes

- Added `ExamplePhrases`, a bundled list of phrases that introduce examples, such as `like`, `such as`, and `for instance`, drawn from Wiktionary's `for example` entry and the synonyms it lists for its "as an example" sense.
- Bundled `example_phrases.txt` as a package resource, so the list loads the same way on every platform.
- Added regression coverage for finding a listed phrase at the end of text.

### Notes

- `1.0.2` adds public API for the shared example phrase list.

---

## [1.0.1] - 2026-11-06

Shared capitalized spellings for every KeyVox surface that decides a word's capitals.

### Includes

- Added `CapitalizedSpellings`, the bundled list of words spelled only with capitals, such as `Monday`, `Sarah`, and `iPhone`, moved here from `KeyVoxPredictiveKeyboard` so the keyboard and dictation share one list.
- Bundled `capitalized_spellings.txt` as a package resource, so the list loads the same way on every platform.
- Added `KeyVoxLinguisticsResources.configure(bundleURL:)` so hosts outside an application bundle can point the package at its copied resources before first use.
- Added `PunctuationNamePhrases`, a bundled list of phrases where a punctuation mark's name is an ordinary word, such as `trial period`, `serial comma`, and `sigmoid colon`, including medical phrases from MeSH 2026 such as `irritable colon` and `colon adenocarcinoma`, so dictation keeps those names as words on every platform.
- Added `GreetingPhrases`, a bundled list of spoken greetings, farewells, and thanks, such as `hey`, `see you tomorrow`, and `thank you`, drawn from Wiktionary, Tatoeba, WordNet, and Apple's lexicon, so dictation can tell a name spoken to someone on every platform.
- Tagged a word written with an attached `'s` as the word it is attached to in the portable analyzer, matching how its model was trained, so possessives of less common nouns read as nouns and contractions such as `that's` and `let's` read as their first word.

### Notes

- `1.0.1` adds public API for the shared capitalized spellings, punctuation name phrase, and greeting phrase lists.

---

## [1.0.0] - 2026-09-12

Initial shared linguistic-analysis package for native Apple and portable KeyVox clients.

### Includes

- Defined shared token, lexical-role, feature, grouping, and analysis types behind a platform-neutral analyzer interface.
- Added the Apple analyzer for native Natural Language framework evidence and a Unicode analyzer for portable word boundaries.
- Added portable English role inference backed by host-provided perceptron and WordNet resources.
- Added health evaluation that distinguishes valid empty analysis from missing lexical evidence within the caller’s requested range.
- Added health-routed analyzer construction that retains healthy platform results and uses a configured portable fallback only for a normalized matching language.
- Documented the licenses and notices required when distributing the supported linguistic resources.

### Notes

- `1.0.0` establishes the shared source of truth for linguistic capabilities and fallback routing.
