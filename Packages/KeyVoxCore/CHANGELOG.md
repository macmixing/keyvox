# Changelog

All notable changes to `KeyVoxCore` will be documented in this file.

The format loosely follows Keep a Changelog and the package uses semantic versioning for internal engine tracking within the KeyVox monorepo.

---

## [1.4.1] - 2027-01-01

Everyday words are no longer replaced by a dictionary entry that only resembles them. Words that sound like an entry now become it, however they were spelled. Dictionary entries of any length are matched, and entries with symbols, typographic apostrophes, or letters like ß and œ are written correctly. With Whisper and Parakeet, the recording helps decide where an entry belongs.

### Includes

- Let an everyday word become an entry it only resembles when both have the same consonants, at least three of them, and a close spelling, and the words around it call for a name. Before, one or two shared consonants were enough.
- Kept entries working for everyday words they spell the same, and for everyday words pronounced the same when the entry has no capitals, since it is then another spelling.
- Kept split plurals of an everyday entry, and a heard middle initial before an everyday last name that sounds the same.
- Let two short everyday words join into an entry only when their full pronunciations hold its consonants.
- Stopped an entry of two to four words from matching words on both sides of a sentence end or line break. The period of a title or an initial does not end a sentence.
- Added regression coverage for everyday words that sound like an entry, are spelled like it, or are its other spelling, and for entries next to a sentence end.
- Compared the words no other rule corrects with the entries by their phonemes, one word or up to five together. The less is known about the words, the less exactly they have to sound like the entry.
- Let a name become an entry that is another spelling of it, when both are pronounced the same.
- Kept plural and possessive endings, everyday words, numbers, and text in other languages as they were heard.
- Kept an abbreviation apart from an entry that is another one or has other consonants, a known part of a hyphenated word from an entry of its own, a name ending in "s" from the plural of an entry, known words from an entry without one of their consonants, and email addresses, web addresses, and paths as written.
- Kept everyday words that sound exactly like an entry, articles and prepositions beside a known word, full names of people and places, also with a comma inside, possessive endings, ordinary words without a pronunciation, and an "ing" written without its "g".
- Asked more of a word that looks like a plural, of a lowercase word beside an entry that is an ordinary word, and of a word with a consonant missing from a well-known name.
- Kept a long word, such as the name of a medicine, from becoming an entry of the same family that differs by a whole consonant or in one part, while a misspelling of the entry still becomes it.
- Kept a short name apart from an entry with another consonant, first sound, or number of syllables, a full name apart from a short entry with another consonant, a name and an ordinary word beside it from becoming one entry, and an article with the noun behind it.
- Let a name after a title, a relative, or a weekday become another spelling of it, and let rare words and made-up compounds become an entry they sound very close to.
- Chose between entries that sound the same by their spelling, whatever their order.
- Corrected an entry said alone when the speech engine heard English.
- Added regression coverage for words, names, endings, close entries, and languages.
- Matched dictionary entries of more than four words when every word is the entry's, is pronounced the same, or is a close misspelling of it, with either spelling of a number in them. The entry closest to the text wins over others that sound the same.
- Stopped repeating an entry's symbols that are already in the text, in any form of the same mark or after a space, and stopped adding them to ordinary words, short words, and single letters, unless letters and digits said one by one spell exactly the entry.
- Kept words that already read like an entry from being changed in part by another entry, including one that also takes the words next to them.
- Stopped replacing the word after an entry that ends in one or two letters, and kept the possessive ending after entries of several words and after entries in capitals.
- Matched an entry with an apostrophe to text with either a straight or a typographic one, and replaced a letter spoken before it, like the O of a surname, together with the name.
- Compared saved entries with `DictionaryTextNormalization.duplicateEntryKey`, so the same entries count as duplicates as before.
- Added regression coverage for symbols in every position and form, long entries, text that is already correct, apostrophes, and letters without a decomposition.
- Compared entries with the recording of each chunk while the speech engine still holds it, through `KeyVoxWhisper` and `KeyVoxParakeet`. An entry that sounds somewhat like the words heard is added when the recording supports it, and a change is refused when the recording speaks against it.
- Asked for more evidence in place of a known word, a single word, or a well-known name.
- Stopped adding an entry with another number of syllables in place of a single known word, rare ones included, and of a long word however it was heard: known or not, with a capital, or in pieces. Only pieces that lack a syllable may still be the entry, when it fits the recording nearly as well.
- Asked for an entry that fits nearly as well as the words, too, in place of a long word that only shares much of its sound with it, and of a single word the speech engine was sure of. A short name that differs by one similar sound can still be taken for the other.
- Left the choice between words that are pronounced the same to the matcher, since no recording can tell them apart.
- Left the words as they are when the recording finds an entry clearly less likely than them, however long the entry is, so that one name is not taken for another that shares much of its sound, as with medicines.
- Kept what the check has worked out about a dictation of one chunk for the later cleanup, so that its text is gone through once whatever the recording decided.
- Let the recording correct a name after a title or beside another name, which the matcher leaves as heard.
- Settled most entries with what the speech engine answered while it transcribed, and limited how often it may run again for the others, so the check stays short beside the transcription. Nothing is kept without entries.
- Took over what the matcher found for the check in the later cleanup, instead of working it out twice.
- Carried the refusals to the cleanup with `TranscriptionProviderResult`, so every paragraph and list version of a dictation agrees.
- Left the text to the matcher alone where nothing can be compared: in other languages than English, with an empty dictionary, with dictionary hints in use, and with models that cannot tell how likely other wordings are.
- Added regression coverage for added and refused entries, several chunks, and the versions of one dictation.

### Notes

- `1.4.1` tracks the everyday word guard, matching by sound, and the check against the recording. An entry that sounds exactly like an everyday word is now applied less often, since the word itself is far more likely to be meant.
- `1.4.1` tracks the matching of long entries and of entries with symbols. An entry whose words alone are an ordinary word, like a name that ends in an exclamation mark, is no longer written over that word in lowercase.

---

## [1.4.0] - 2026-12-28

Dictionary correction does far less work, most of all with a large dictionary, and corrects exactly what it did before. A spoken colon no longer slows a dictation down when the dictionary is large. Long dictations take far less time and memory to check for spoken lists. Detected lists and numbers are unchanged. Cleaning up a dictation in every combination of paragraph and list formatting no longer repeats the same work. All of the texts are unchanged. Hosts can unload the Whisper model while dictation is idle and have it ready again by the end of the next recording. A value said with a part of the day behind it stays a number.

### Includes

- Added an index of the compiled dictionary entries by phrase, sound, first token, and last token. Standard, three-token, merged-token, and exact-join matching look up the entries they can use instead of checking every entry.
- Limited standard scoring to entries that can meet `ReplacementScorer.minimumPhoneticSimilarity`, using the scorer's own similarity.
- Stopped split-word matching from rebuilding the set of one-word entries and repeating the same sound encoding for each entry.
- Measured the similarity of short ASCII texts with a bit-parallel edit distance. The values are the same as before.
- Added regression coverage that compares every lookup with a pass over the whole dictionary.
- Searched the dictated text only for the dictionary entries that contain the word heard as a spoken colon, instead of for every entry each time such a word was heard. The same words become a colon and the same words stay as spoken.
- Added regression coverage for entries around the word written in another case, with or without accents, with several words, or with punctuation, for entries that cover only part of the word, and for several such words in one text.
- Stopped checking whether the text between two number words is one spelled-out number once it is longer than any spelled-out integer can be. The limit sits above the longest spelling the system's rules can produce in any locale, and spacing does not count toward it.
- Looked for a list number attached to a web address only in words that run into one, instead of trying every beginning of every word.
- Added regression coverage for the longest spelled integers in every locale, stretched spacing, markers far apart, and a marker attached to a domain.
- Shared the cleanup stages between the runs that make one dictation's paragraph and list versions. A stage's output is reused only when its input is exactly the same, including how accents are encoded.
- Kept the shared outputs with the dictation they belong to, so they are dropped when it is done and dictations that overlap never see each other's.
- Added regression coverage for shared runs against separate runs, repeated analysis, and overlapping dictations with different dictionaries.
- Added `prepareForDictation()` to `DictationModelLifecycleProviding` for hosts to call as recording starts. It does the same as `warmup()` unless a provider needs more. `WhisperService` loads a model that is not in memory and runs it once on silence, so the dictation is not the slower first run after a load. A recording that ends during the load skips the silent run.
- Added `isModelLoading` to `WhisperService`. It is true from the moment a load is scheduled until its result is installed or the load is cancelled, and includes the voice activity detector.
- Kept a decimal in front of a part of the day when `KeyVoxLinguistics` reads it as the value of something, such as a measurement. A dotted time there still gets its colon.

### Notes

- `1.4.0` tracks the dictionary matching index. Rebuilding it after a dictionary edit takes slightly longer, and it holds more memory per entry than before.
- `1.4.0` tracks the faster spoken colon lookup in large dictionaries.
- `1.4.0` tracks the long dictation list detection fix. It also applies with list formatting off, since the final period check uses the same detection.
- `1.4.0` tracks the shared cleanup of one dictation's paragraph and list versions.
- `1.4.0` tracks the new preparation and loading state. `warmup()`, unloading, and transcription are unchanged.
- `1.4.0` tracks the change to `TimeExpressionNormalizer`.

---

## [1.3.18] - 2026-12-20

English pronunciation moved out to KeyVoxLinguistics, and the Whisper speech range fades compile on Android.

### Includes

- Moved the pronunciation lexicon, phonetic encoder, numeric spellings, token normalization, and their bundled resources to the `KeyVoxPronunciation` product in `KeyVoxLinguistics`. Dictionary matching and Whisper continuation casing read them from there.
- Removed `pronunciationLicensesText` and `pronunciationSourcesLockText` from `KeyVoxCoreResourceText`; `KeyVoxPronunciationResources` provides both.
- Fixed two compile errors in the Whisper speech range fades when building for Android. Apple platforms keep the same calculations.

### Notes

- `1.3.18` tracks the pronunciation move to `KeyVoxLinguistics` and the Android compile fix. Hosts that used the pronunciation types from `KeyVoxCore` import `KeyVoxPronunciation` instead.

---

## [1.3.17] - 2026-12-04

Spoken lists now format when an item runs several sentences, everything said after the last number stays in the last item, and French and German items no longer end with a leftover joining word. Quiet speech is now lifted before transcription, and Whisper hears more of the audio around each stretch of speech.

### Includes

- Allowed several sentences between two list numbers when each number starts its own sentence and is followed by its delimiter, such as `One, … Two, …`. The word and character limits still apply to every pair of numbers, so long prose that happens to contain two numbers stays unformatted.
- Removed list end detection. Everything spoken after the last list number now stays in the last item instead of being split off at a sentence end, a paragraph break, a comma, an email address, or a listed English transition word.
- Removed `trailingText` from `DetectedList`, since a detected list no longer has text after it.
- Removed a joining word left at the start or end of a list item by its word role in the dictation language instead of a fixed English word list. Languages without word roles keep item edges as spoken.
- Added regression coverage for multi-sentence items between clearly spoken numbers, joining-word removal between French and German items, and speech kept on the last item.
- Lifted quiet speech before transcription with a soft limit when a capture's speech level sits well below a normal level, so quiet dictation is less likely to come back empty or incomplete. Captures at a normal level, isolated clicks, and steady background noise are left as they were, and samples that are not finite numbers are treated as silence.
- Padded each Whisper speech range by another 130 ms, kept pauses of up to 300 ms between ranges as spoken, and joined longer gaps with 300 ms of the surrounding source audio faded out and back in over 15 ms instead of inserted silence.
- Left the added padding at the end of a Whisper chunk out of the trailing-cutoff retry check, so the padding alone no longer causes a second decode.
- Kept the first Whisper result when its retry is more likely to be silence, or repeats words in a loop that the first result does not.
- Added regression coverage for quiet speech, clicks, steady noise, non-finite samples, padded and faded Whisper speech ranges, and the stricter retry choice.

### Notes

- `1.3.17` tracks multi-sentence list items, the removal of list end detection, joining-word removal by word role, quiet speech lifting, the wider Whisper speech ranges, and the stricter Whisper retry choice.

---

## [1.3.16] - 2026-11-29

A spoken letter followed by a word no longer turns into a dictionary entry that only shares the word's spelling, and laughter written with hyphens, such as `ha-ha`, now loses the hyphens.

### Includes

- Stopped a single letter and the word after it from joining into an entry when the letter is pronounced differently from the part of the entry before that word, such as `G board` or `K board` becoming `Cueboard`. A letter pronounced the same still joins, so `Q Board` still becomes `Cueboard`, and entries that start with the letter itself still join, such as `X code` becoming `Xcode`.
- Added regression coverage for spaced letters pronounced differently from the entry and for entries that start with the spoken letter.
- Removed the hyphens from laughter that a model writes with them, so `ha-ha` becomes `haha` and longer runs such as `ha-ha-ha` follow the same cleanup as their spaced versions. Words that only contain those letters, such as `aha-ha`, `ha-hat`, or `mwa-ha-ha`, and laughter inside email and web addresses keep their hyphens.
- Added regression coverage for hyphenated laughter, hyphenated words that are not laughter, and addresses that contain laughter.

### Notes

- `1.3.16` tracks the spaced-letter dictionary matching fix and the hyphenated laughter cleanup.

---

## [1.3.15] - 2026-11-17

Dictionary messages, the `Auto Detect` language option, and the fallback microphone name are now translatable, including Latin American Spanish and Canadian French versions.

### Includes

- Made the dictionary error and warning messages, the `Auto Detect` language option, and the fallback microphone name translatable through a package string catalog read from `KeyVoxCoreResources.bundle`, so hosts that supply Core resources keep working.
- Started dictation language names with a capital letter in every language, since they stand alone in pickers and lists where locale data writes some of them in lowercase.
- Added Latin American Spanish (`es-419`) beside Spain Spanish (`es`), using Latin American wording where it differs, such as `No se pudo` and `Ingresa`.
- Added Canadian French (`fr-CA`) beside France French (`fr`); the wording reads the same in both.

### Notes

- `1.3.15` tracks translatable dictionary messages, the `Auto Detect` option, and the fallback microphone name.

---

## [1.3.14] - 2026-11-16

Dictionary entries with more than one word no longer replace ordinary words or counted numbers that only share part of the entry.

### Includes

- Stopped a multi-word entry from replacing a different word next to a shared exact word, such as `basic dictation` becoming `Big Dictation`. A different known word now stands in for an entry word only when both have the same consonant sounds and close spellings, so `Levin Time` still becomes `Leven Time`.
- Kept numbers from becoming a different number, such as `seventy labs` or `eight pilots`. A cardinal number can still stand in for an entry word, such as `11 time` or `eleven time` becoming `Leven Time`, while an ordinal such as `11th time` and a count such as `eleven times` or `eleven time zones` stay as spoken.
- Added regression coverage for unrelated head words, close name spellings, numbers that count or order a word, and lowercase possessive names.

### Notes

- `1.3.14` tracks the multi-word dictionary matching fix for unrelated words and numbers.

---

## [1.3.13] - 2026-11-11

A spoken colon after a phrase that introduces examples, such as `like` or `such as`, now becomes punctuation.

### Includes

- Converted the spoken word `colon` into a colon after a phrase from `ExamplePhrases`, such as `things like colon`, `snacks such as colon`, or `tools for instance colon`, where a preposition before it used to keep it as a word.
- Kept `colon` as a word after other prepositions such as `between colon`, after an example phrase when it runs straight into a conjunction or preposition such as `such as colon and liver` or `a word like colon in the box`, and kept a misheard spelling such as `Colin` as a name after an example phrase, such as `friends like Colin`.
- Added regression coverage for spoken colons after example phrases, for the word `colon` joined to the rest of the sentence after them, and for names after them.

### Notes

- `1.3.13` tracks the spoken colon after example phrases fix.

---

## [1.3.12] - 2026-11-07

Parakeet now reports whether its model actually loaded, so an app can confirm a model is ready before telling the user.

### Includes

- Added `ParakeetService.isModelLoaded`, which is true only once the Parakeet model is loaded in memory and stays false when loading fails.
- Added regression coverage for a failed load leaving the model unloaded.

### Notes

- `1.3.12` tracks the Parakeet model loaded state.

---

## [1.3.11] - 2026-11-06

Spoken periods, commas, and colons now become punctuation, and capitals that belong to a word survive a spoken comma or ellipsis.

### Includes

- Converted spoken `period` and `full stop` into a period and spoken `comma` into a comma, at the end of a dictation or mid-sentence, with the next sentence capitalized after a spoken period.
- Left one mark when the transcriber already added punctuation after the spoken word, collapsed repeated spoken periods or commas into one, and dropped a spoken period or comma next to a spoken question mark or exclamation.
- Converted a spoken period after a comma, such as `I'll go out with him, period`, and a spoken period mid-sentence before any following word, such as `I'm done period see you later` and `the store period and I left`, without relying on the transcriber's own trailing period.
- Kept `period`, `full stop`, and `comma` as words when they follow a determiner such as `this period` or `my period`, end a describing phrase opened by a determiner or preposition such as `a long period`, `a really hard period`, or `in first period`, name a numbered period after a preposition such as `in period two`, belong to a listed phrase such as `the trial period`, `during lunch period`, `a serial comma`, or `the Oxford comma`, are followed by words that need them as a noun such as `the holiday period starts` or `period dramas`, or start a dictation with `comma`.
- Kept a spoken period on a one-word dictation and kept a trailing spoken comma without adding a period after it.
- Lowercased a capital the transcriber put on the word after a spoken comma, while keeping names, capital-only words such as `Monday` and `English`, dictionary entries, `I`, and acronyms.
- Shared the same continuation casing rules with inline ellipses, so capital-only words and names keep their capitals after a spoken ellipsis too.
- Converted a spoken colon, including the transcriber's `, Colin,` but not a longer name such as `Colton`, whenever words come before it in the dictation and either come after it or it ends the dictation, keeping it as a word only inside hyphenated words such as `semi-colon` or dictionary entries such as a surname, listed phrases such as `sigmoid colon`, `colon cancer`, and `the word colon`, or after a determiner or preposition. The written word `colon` also stays a word when it opens a sentence and runs into a noun or verb, such as `Colon health`, and a misheard spelling such as `Colin` stays a name after a phrase that opens with a greeting, farewell, or thanks such as `hey`, `see you tomorrow`, or `thank you`, or next to a spoken punctuation mark, such as `Colin comma` or `period Colin`.
- Replaced whatever punctuation the transcriber put around a spoken colon, such as `. Colin,`, `! Colin`, `, Colin?`, or `, Colin;`, with the written colon, keeping the line breaks around it, and checked the phrase before a period for a greeting, farewell, or thanks the same way.
- Added regression coverage for spoken periods, full stops, commas, colons, and their capitals on both linguistic analyzers.
- Judged the noun before a spoken terminal command in the finished sentence, so plural-possessive repair works when the command words would make the noun read as a modifier, and the plural-possessive coverage now passes on the portable analyzer too.

### Notes

- `1.3.11` tracks spoken period, comma, and colon punctuation and shared continuation casing.

---

## [1.3.10] - 2026-11-02

Dictionary matching no longer joins two spoken words into a brand-style entry when part of the entry was never said.

### Includes

- Prevented two words that start like a single-word dictionary entry from being joined into it when the rest of the entry was not spoken, such as `link that` becoming `LinkTrak`.
- Applied the same check to long entries, so a long shared start no longer joins words whose ending differs, such as `superlink that` or `superlink thin` becoming `SuperLinkTrak`.
- Compared entry sounds at full length, so long entries are no longer treated as fully spoken just because both sides reach the usual sound limit.
- Kept split brand-style entries matching when the whole entry was spoken, such as `air act's` becoming `AirRack's` and `superlink trak` becoming `SuperLinkTrak`.
- Added regression coverage for split words that only share the start of a dictionary entry, including long entries.

### Notes

- `1.3.10` tracks split-word dictionary matching for brand-style entries.

---

## [1.3.9] - 2026-10-27

List formatting no longer leaves a word repeated before each spoken number stuck to the end of list items.

### Includes

- Left dictation as spoken when the same word comes before every number, such as `step one … step two`, instead of formatting a list that strands that word at the end of each item.
- Removed a spoken `number` before every list number, so `number one eggs number two milk` becomes a list of `Eggs` and `Milk`, while list items that end in `number` keep it.
- Added regression coverage for repeated label words, spoken `number` labels, and list items that end in `number`.

### Notes

- `1.3.9` tracks repeated label word handling in list formatting.

---

## [1.3.8] - 2026-10-24

Dictionary matching no longer replaces a single known word with a dictionary entry it is not pronounced like.

### Includes

- Prevented a known word from being replaced by a single-word dictionary entry when its pronunciation differs from the entry, such as `doom` becoming `Dom`.
- Prevented a known plural word from being treated as the plural of a single-word dictionary entry unless it only adds the plural sound to the entry, such as `dominoes` becoming `Doms`.
- Added regression coverage for pronunciation-checked single words and plurals.

### Notes

- `1.3.8` tracks pronunciation-aware single-word dictionary matching.

---

## [1.3.7] - 2026-10-08

Whisper and Parakeet no longer block app startup while preparing speech detection and dictation models, and dictionary matching handles real words and split entry words more accurately.

### Includes

- Moved Whisper warmup off the main thread, loading the voice activity detector and then the model in the background.
- Ran voice activity detector and Whisper model loads one at a time across Whisper and Parakeet so their initialization never overlaps.
- Made Whisper transcription wait for an in-flight warmup instead of starting a second load.
- Added `WhisperService.preloadIfNeeded()` so model installs can wait until Whisper is fully loaded, matching Parakeet.
- Moved Parakeet voice activity detector creation off the main thread.
- Ended cancelled Parakeet requests as soon as the voice activity detector finishes loading, before analyzing audio.
- Added debug-only timing logs for the Whisper voice activity detector and model loads.
- Added regression coverage for background warmup, preload completion, and reuse of an in-flight voice activity detector and model load.
- Prevented a known word from being replaced by a multi-word dictionary entry when its pronunciation differs from the entry, such as `lifetime` becoming `Leven Time`.
- Rejoined words split by transcription inside multi-word dictionary entries, such as `key vox vibes` becoming `KeyVox Vibes` instead of `KeyVox vibes`.
- Added regression coverage for pronunciation-checked merged words and split words inside multi-word entries.

### Notes

- `1.3.7` tracks background model warmup in the shared Core dictation services and pronunciation-aware dictionary matching.

---

## [1.3.6] - 2026-10-06

Dictionary matching no longer merges words across sentence or clause punctuation.

### Includes

- Prevented split-word dictionary matching from fuzzily joining words separated by punctuation, such as `mix. Go ahead` becoming `MiGo ahead`.
- Kept exact split-word joins across punctuation, such as `Mr. Beast` becoming `MrBeast`.
- Added regression coverage for period, question mark, exclamation point, and comma boundaries.

### Notes

- `1.3.6` tracks punctuation-aware split-join boundaries in the shared Core dictionary matcher.

---

## [1.3.5] - 2026-09-27

Dictionary matching now preserves recognized pronouns instead of replacing them with unrelated names.

### Includes

- Prevented a different single-word dictionary entry from replacing a pronoun, even when their pronunciation scores match.
- Added regression coverage for a pronoun that was incorrectly replaced by a dictionary name.
- Preserved possessive `'s` when a split dictionary match ends with a short word, such as `open AI's` becoming `OpenAI's`.
- Prevented unrelated adjacent words from collapsing into a stylized dictionary entry when phonetic evidence is too coarse.
- Prevented long dictations from splitting continuous speech at a fallback chunk boundary when an earlier non-speech gap is available.

### Notes

- `1.3.5` tracks safer pronoun handling in the shared Core dictionary matcher.

---

## [1.3.4] - 2026-09-18

Exact single-token dictionary matches no longer consume a neighboring word during split-word correction.

### Includes

- Prevented split-join matching from replacing a two-word span when either word already exactly matches the dictionary entry.
- Added regression coverage for preserving the word immediately before an exact stylized dictionary match.

### Notes

- `1.3.4` tracks safer split-join boundaries for exact dictionary matches in the shared Core engine.

---

## [1.3.3] - 2026-09-17

Dictation output deliveries now preserve the identity and transformation style of the utterance that produced them, allowing clients to reject late output from cancelled requests.

### Includes

- Accepted a caller-provided utterance identifier for each pipeline run and retained it in the completed pipeline result.
- Added a structured early-output delivery containing the originating identifier, selected text, and applied style while preserving the existing text-only callback for current clients.
- Added regression coverage for caller-owned identity and style propagation through early output delivery.

### Notes

- `1.3.3` tracks producer-owned dictation identity propagation for clients that need deterministic stale-result rejection.

---

## [1.3.2] - 2026-09-15

Stylized dictionary entries now match lowercase possessive near-misses while preserving the possessive suffix.

### Includes

- Evaluated single-token matches using the normalized form already selected by dictionary scoring.
- Preserved possessive suffixes while restoring the dictionary entry's canonical capitalization.
- Added regression coverage for a lowercase possessive near-miss of an internally capitalized dictionary entry.
- Removed model-generated ellipsis artifacts while preserving explicitly dictated ellipses and continuation casing.

### Notes

- `1.3.2` tracks restored possessive matching for stylized single-token dictionary entries in the shared Core engine.

---

## [1.3.1] - 2026-09-13

Long dictations now deliver their selected text faster by reducing repeated portable linguistic work and moving paragraph and list variant generation after delivery when those variants are not required immediately.

### Includes

- Reused localized spoken-number parsing results instead of repeating the same expensive work for every matching word.
- Allowed the selected dictation result to be delivered before generating its paragraph and list variants when output processing does not require them immediately.
- Reused the selected result as its matching deterministic variant instead of processing it a second time.
- Preserved precomputed variants when downstream model-based output processing requires them.
- Added regression coverage for delivering selected text before deferred variants are generated.
- Removed mistaken possessive apostrophes from plural nouns before spoken exclamation-point and question-mark commands, including correct `ies` and `es` plural endings.

### Notes

- `1.3.1` tracks the shared long-dictation latency fix for portable linguistic analysis and deterministic paragraph and list variants.

---

## [1.3.0] - 2026-09-13

Dictionary entries with embedded numbers now match their naturally spoken forms.

Core now also provides portable audio, resource, linguistic, and runtime boundaries shared by Apple and Android clients while preserving platform-native behavior where it is healthy.

### Includes

- Expanded digit runs inside alphanumeric dictionary terms into spoken-number phrase variants while preserving surrounding text segments.
- Restored canonical dictionary casing when an exact single-token entry is transcribed as two space-separated tokens ending in `s`.
- Retained numeric source alignment for each expanded digit run so unrelated spoken numbers remain ineligible.
- Added regression coverage for spoken matching of an alphanumeric brand and structural coverage for multiple embedded number segments.
- Required numbered lists to contain consecutive spoken markers instead of converting repeated `one` markers across paragraphs into a sequence.
- Added portable WAV decoding, PCM resampling, and audio post-processing so non-Apple clients can supply the same speech-ready samples as Apple clients.
- Moved semantic tokenization and lexical evidence behind `KeyVoxLinguistics`, including health-routed fallback when a platform analyzer cannot provide usable evidence.
- Added portable numeric-text protection, file-extension recognition, pronunciation resources, and configurable resource-bundle resolution for non-Apple runtimes.
- Added shared state publishing and injectable Whisper and Parakeet runtime boundaries without changing the platform-native defaults.
- Propagated the selected or detected dictation language through continuation analysis, post-processing, pipeline results, and downstream text processing.
- Added portable linguistic evidence that allows qualifying quantities before following words to receive thousands separators.
- Kept words after inline ellipses lowercase while preserving recognized multiword names, stylized dictionary entries, standalone `I`, first-person `I` contractions, and capitalization at real paragraph breaks.
- Normalized spoken, three-period, and Parakeet-emitted `.dot.dot.` ellipses to Unicode.

### Notes

- `1.3.0` retains the embedded-number dictionary matching tracked for `1.2.9` and adds the shared portability and linguistic-routing capabilities now used by the official KeyVox clients.

---

## [1.2.8] - 2026-09-06

Split stylized dictionary terms now remain singular when their own ending resembles a possessive sound, and sentence-start capitalization no longer makes ordinary text look like a stylized dictionary match.

### Includes

- Required actual suffix evidence before converting a split-word dictionary match into a possessive form.
- Preserved possessive inference when a transcription carries a plural-like suffix and the following context supports possession.
- Added regression coverage for singular stylized terms followed by nouns.
- Required actual Unicode uppercase characters before enabling the internal-capitalization fallback for stylized dictionary entries.
- Added regression coverage ensuring punctuation is not treated as uppercase evidence.
- Recognized capitalization after every sentence boundary as sentence-start capitalization, preventing later sentences from enabling stylized dictionary fallback.
- Preserved year references in counterfactual temporal clauses without treating them as grouped quantities.

### Notes

- `1.2.8` tracks stricter possessive inference and sentence-aware capitalization evidence for stylized dictionary matches in the shared Core engine.

---

## [1.2.7] - 2026-09-02

Numbered lists now remain detectable around unrelated numbers, multiword dictionary replacements require phonetic agreement for every changed word, and dictionary processing now uses only actual user-visible entries.

### Includes

- Trusted strong consecutive marker patterns while preserving unrelated numeric values inside list-item content.
- Allowed explicit two-item lists and lists with three or more sequential markers to remain valid when later content contains higher numbers.
- Preserved the skipped-marker safeguard for ambiguous undelimited two-item sequences.
- Added regression coverage for numeric ranges after a final list marker and unrelated numbers between a longer sequence of list markers.
- Required each changed word in an aligned multiword dictionary candidate to independently pass the phonetic threshold, preventing an exact shared word from masking an unrelated word during plural or possessive matching.
- Added regression coverage ensuring `six dictations` does not match `Big Dictation`.
- Removed the hidden built-in entries for KeyVox, KeyVox Speak, and KeyVox Vibes so matching and transcription hints now use only entries stored in the user's dictionary.
- Added the initial KeyVox entry definition used by fresh installations as a normal dictionary entry that users can edit or delete.

### Notes

- `1.2.7` tracks mixed-number list-pattern detection, stricter multiword dictionary phonetic alignment, and the removal of hidden built-in dictionary entries in the shared Core engine.

---

## [1.2.6] - 2026-08-23

Spoken quantities now preserve complete hundreds-and-thousands values, Parakeet rejects captures without detected speech, and stylized dictionary terms correct reliably before title-cased words.

### Includes

- Replaced the fixed spoken-quantity word limit with grammatical number-span detection that continues through the complete quantity.
- Derived number-magnitude tokens from the package's spell-out formatter and used lexical classifications for conjunctions and leading determiners without hard-coded English words.
- Normalized article-led hundreds within larger quantities and retained complete trailing hundreds, tens, and units.
- Added regression coverage for both partial-grouping failures.
- Integrated Whisper and Parakeet with the provider-neutral `KeyVoxVoiceActivity` package, preventing captures without detected speech from reaching the Parakeet decoder and producing hallucinated text.
- Allowed unknown stylized-word phonetic near-misses to match before title-cased words without requiring those following words in the dictionary, while preserving safeguards for known words and names.
- Preserved distinct model-recognized mixed-case product names when their internal capitalization boundaries conflict with a stylized dictionary candidate, preventing `MacPaste` from being rewritten as `MrBeast` based on coarse phonetic similarity.
- Required non-exact dictionary replacements to pass a shared phonetic similarity gate before spelling and context can approve them, preventing unrelated-sounding words from matching.

### Notes

- `1.2.6` tracks complete spoken-quantity grouping repair and Core integration with shared provider-neutral VAD gating.

---

## [1.2.5] - 2026-08-16

More reliable dictionary matching for stylized entries with plural and possessive endings.

### Includes

- Recovered short trailing forms relative to stylized single-token dictionary entries without relying on entry-specific suffix rules.
- Inferred possessive replacements only when the following context supports possession, preserving plural forms before verbs and conjunctions.
- Preferred direct exact dictionary forms over candidate-relative alternatives so an exact entry cannot become ambiguous with its shorter base entry.
- Added regression coverage for possessive recovery, plural preservation, and exact-entry precedence.
- Separated standard candidate scoring, threshold calculation, single-token safety evaluation, and shared policy from replacement orchestration without changing matcher behavior.

### Notes

- `1.2.5` tracks candidate-relative trailing-form matching refinements in the shared Core engine.

---

## [1.2.4] - 2026-08-14

Spoken question and exclamation commands now convert reliably after natural clauses while punctuation noun phrases stay intact.

### Includes

- Expanded determiner-ending command recognition across direct, adverbial, particle-led, and adjective-preposition clause shapes.
- Made eligible short clauses convert consistently when they appear after earlier sentences in the same transcription.
- Covered natural adverbial dictation such as `I really appreciate that exclamation point.` without requiring a modal verb.
- Preserved explicit terminal questions that refer to punctuation noun phrases instead of dictating punctuation commands.
- Ensured continuation text is capitalized when spoken question-mark and exclamation-point commands insert a new sentence boundary.
- Added focused coverage for the supported clause structures and multi-sentence transcription behavior.
- Required every anchored stylized split-join tail to retain spelling or phonetic resemblance to the dictionary entry, preventing short unrelated phrases such as `link the` from collapsing into `LinkTrak`.
- Suppressed transcription post-processing and pipeline debug traces during XCTest runs while preserving normal debug console output in app sessions.

### Notes

- `1.2.4` tracks the spoken terminal punctuation completion refinements used by shared dictation clients.

---

## [1.2.3] - 2026-08-08

Stylized spoken-number dictionary matching and deterministic post-processing log suppression.

### Includes

- Expanded formatter-generated cardinal aliases so joined stylized number words can resolve from both digit and fully spoken transcription forms without entry-specific wording.
- Added regression coverage for joined compound tens and hundreds across numeric and spoken dictionary inputs.
- Included commit `891787b`, which preserves the caller's debug-logging state across serialized synchronous and asynchronous post-processing so disabled deterministic logs remain suppressed.
- Removed the leftover abbreviation period between normalized meridiem times and capitalized continuation text, so `11 a.m. Eastern` becomes `11:00 AM Eastern`.
- Removed the relaxed two-token possessive threshold that could rewrite unrelated prose such as `Levin means` as a dictionary entry with an inferred possessive suffix, while preserving valid multi-token possessive recovery.
- Added regression coverage for the unrelated pronunciation case.
- Improved split-join possessive recovery before adjective-plus-noun phrases, so `cue boards latest update` resolves to `Cueboard's latest update`.
- Added regression coverage for adjective-plus-noun possessive context.

### Notes

- `1.2.3` tracks stylized spoken-number dictionary matching and deterministic post-processing log suppression in the shared Core engine.

---

## [1.2.2] - 2026-08-05

Thousands-grouping, numeric dictionary matching, stylized-capitalization, and emoji-boundary normalization fixes with regression coverage.

### Includes

- Added VAD-aware Whisper speech-range selection that removes trailing and inter-speech silence before decoding while preserving logical paragraph chunk boundaries, reducing hallucinated text from accepted silence.
- Moved transcription post-processing and deterministic variant generation onto a serialized background queue so longer dictation results do not block UI work while preserving the synchronous API for callers that require it.
- Delivered no-speech dictation completions asynchronously on `MainActor`, matching the successful transcription callback isolation.
- Preserved four-digit year forms with stacked uncertainty qualifiers such as `like at least` across numeric and spoken-number normalization paths.
- Preserved coordinated year references in noun contexts while continuing to group nearby quantities.
- Reworked four-digit year-versus-quantity detection around contextual evidence instead of individual sentence-shape branches, preferring ungrouped years when the context is ambiguous while retaining grouping for clear quantities such as standalone values, plural noun complements, partitive phrases, and quantity modifiers.
- Preserved prepositional and clause-based year forms, including simple references such as `in 2015`, even when the lexical tagger labels a neighboring alphabetic token as an unclassified word.
- Preserved explicit temporal years beyond the common year range, including `year 3000`, while continuing to group unqualified quantities such as `3000`.
- Protected nominal identifiers such as PIN numbers from grouping while retaining grouping for noun-based count and total-number quantities.
- Added number-aware dictionary variants so digit, cardinal, ordinal, and phonetic number forms can resolve to the same custom entry across hyphenated and joined phrase shapes.
- Updated dictionary phonetic encoding to use canonical cardinal pronunciations for numeric and ordinal tokens.
- Required number-shaped dictionary candidates to preserve numeric alignment and strong evidence for nonnumeric companion words, preventing unrelated plural or possessive tails from triggering replacements.
- Preserved model-emitted stylized mixed-case tokens such as `eBay` at sentence and list boundaries while continuing to capitalize ordinary list items.
- Added emoji-aware sentence and line-boundary capitalization while leaving emoji-following continuation text lowercase when it follows ordinary prose.
- Added regression coverage for mixed-format inputs with preformatted and unformatted quantities, affected year forms, and nominal identifiers.
- Added regression coverage for numeric dictionary substitutions, joined and hyphenated entries, cardinal and ordinal forms, and unrelated-tail false positives.
- Added regression coverage for stylized casing, ordinary list-item capitalization, and emoji sentence boundaries.

### Notes

- `1.2.2` tracks the thousands-grouping, quantity-protection, numeric dictionary matching, stylized-capitalization, and emoji-boundary behavior used by shared dictation clients.

---

## [1.2.1] - 2026-08-02

Safer pronunciation-aware dictionary correction with complete multi-token phrase recovery.

### Includes

- Corrected acronym-bearing dictionary entries using pronunciation evidence, allowing spoken equivalents such as `chat GBT` to resolve to `ChatGPT` while leaving unrelated prose such as `chat got` unchanged.
- Applied the pronunciation safeguard consistently across standard, merged-token, middle-initial, compressed-tail, and split-join matching so equivalent input is handled the same way regardless of where the acronym appears or how the recognizer divides the phrase.
- Added exact three- and four-token phrase recovery so the matcher consumes the complete spoken span, turning `data api client` into `DataAPIClient` instead of replacing only `api client` and leaving a duplicated `data` prefix.
- Preserved established merged-token and stylized dictionary corrections while adding the new pronunciation safeguard.
- Extended dotted-domain protection across two-, three-, and four-token join windows so website text cannot be collapsed into a dictionary entry.

### Notes

- `1.2.1` bumps the tracked patch engine version for `KeyVoxCore` to cover pronunciation-aware acronym correction, complete multi-token phrase recovery, and domain-safe joining used by shared dictation clients.

---

## [1.2.0] - 2026-08-01

Shared Whisper Base language selection and voice-activity gating for dictation clients.

### Includes

- Added a shared dictation-language value and localized display-name formatter for consistent language presentation across app clients.
- Added a Whisper Base language catalog that exposes Auto Detect and the languages supported by the installed Base model without duplicating language lists in platform code.
- Added Whisper service language configuration with automatic fallback for unsupported values.
- Applied the configured language during model warmup and at the beginning of each transcription request so one request keeps a consistent language across all audio chunks.
- Added a whole-capture voice-activity gate that rejects recordings with no detected speech before Whisper decoding, preventing steady background noise from producing hallucinated text.
- Preserved the complete original recording whenever speech is detected so voice-activity detection does not trim valid words from transcription input.
- Kept transcription available through the existing decoder safeguards when voice-activity analysis is unavailable.
- Added diagnostic output for voice-activity probabilities, detected speech ranges, audio-to-ambient measurements, and primary-versus-retry decode selection.
- Prevented normalized compact times from being processed twice when the minute component is also a valid hour, avoiding output such as `8:10:00 PM` for `810 PM`.
- Allowed whitespace-delimited single-letter split pronunciations to match single dictionary terms when the remaining tail matches exactly and spelling and phonetic evidence are strong, while retaining the existing short-token and common-word safeguards.
- Prevented unanchored plural split/join matches from collapsing unrelated phrases such as `main goes` into stylized dictionary entries.
- Improved stylized dictionary matching across titlecase, list, noun, and particle contexts while preserving common-word protection and ranking only eligible stylized short-token candidates.
- Preserved sentence periods after normalized spoken email addresses when the following sentence is initially overcaptured as part of the domain.
- Expanded year-context detection across numeric and spoken-number paths to preserve four-digit years with leading or trailing uncertainty and stacked qualifiers, including `in 2012 maybe`, `in maybe 2015`, and `since at least 2012`, while continuing to add thousands separators to similarly phrased quantities such as `I need at least 2000`.
- Corrected incidental title casing at Whisper continuation-segment boundaries while preserving proper names and dictionary-defined casing.

### Notes

- `1.2.0` bumps the tracked minor engine version for `KeyVoxCore` to cover reusable Whisper language selection and voice-activity gating for dictation clients.

---

## [1.1.1] - 2026-07-21

Spoken terminal punctuation completion for determiner-ending clauses.

### Includes

- Converted eligible spoken terminal punctuation after determiner-ending phrases, including `I'm happy to hear that exclamation point.` becoming `I'm happy to hear that!`.
- Preserved the existing determiner back-reference behavior for natural phrases such as `I'm a fan of that exclamation point` becoming `I'm a fan of that!`, even when the recognizer omits terminal punctuation.
- Kept ordinary punctuation-word references such as `I typed that question mark.` and short protected determiner edges unchanged.
- Added shared normalizer and full post-processing coverage for punctuated and unpunctuated determiner-ending commands.

### Notes

- `1.1.1` bumps the tracked patch engine version for `KeyVoxCore` to cover spoken terminal punctuation completion used by shared dictation clients.

---

## [1.1.0] - 2026-07-15

Shared deterministic paragraph and list variant controls with dictionary matching protections.

### Includes

- Added shared deterministic state and control types so clients can toggle paragraph or list formatting without changing the other setting.
- Added a shared variant resolver that selects an existing rendered result when available and otherwise restores the saved deterministic source variant.
- Added deterministic text formatting that collapses paragraph breaks while preserving ordered-list line structure when lists remain enabled.
- Added post-rewrite layout adjustment across all four paragraph and list state combinations.
- Required known plural homophone candidates to share their full pronunciation before receiving the relaxed dictionary match boost, preventing unrelated words such as `checks` from becoming `cues` while preserving valid homophones such as `queues` and `cues` regardless of spelling.
- Allowed strong stylized dictionary corrections beside titlecase product context, restoring matches such as `Keybox Core` to `KeyVox Core` while retaining protection for unrelated name-like phrases.
- Added shared-engine coverage for target-state selection, saved and rendered source selection, paragraph collapse, list-line preservation, and post-rewrite formatting.
- Added shared-engine coverage for rejecting unrelated plural pronunciation collisions while preserving differently spelled plural homophone corrections.
- Added shared-engine coverage for strong stylized matches before titlecase product context while preserving unrelated titlecase phrase protection.

### Notes

- `1.1.0` bumps the tracked minor engine version for `KeyVoxCore` to cover shared deterministic paragraph and list variant controls plus dictionary match protections used by dictation clients.

---

## [1.0.20] - 2026-07-12

Terminal period completion for ordinary dictation prose.

### Includes

- Added a shared terminal-period normalizer that completes eligible multi-word prose when it has no sentence-ending punctuation.
- Replaced a terminal comma with the completed period so model-supplied commas do not produce `,.`.
- Preserved existing terminal periods, questions, exclamations, numbered lists, list items, trailing whitespace, and prose containing embedded domains or URLs.
- Kept non-prose output unchanged for standalone math, numeric or time-only results, heading-like labels, laughter-only utterances, and terminal email or website lines.
- Removed incidental single-word ASR periods while preserving explicit spoken question and exclamation punctuation.
- Updated post-processing and pipeline coverage to reflect the completed-prose output contract and the protected non-prose cases.

### Notes

- `1.0.20` bumps the tracked engine version for `KeyVoxCore` to cover consistent terminal punctuation across shared dictation clients.

---

## [1.0.19] - 2026-07-07

Dictionary matcher hardening for random Whisper titlecase output.

### Includes

- Made dictionary matching require corroboration before replacing known titlecase words with weakly similar dictionary entries, reducing accidental replacements caused by recognizer casing noise.
- Prevented common words from using plain titlecase capitalization alone as stylized dictionary evidence.
- Preserved supported structural-context dictionary corrections while keeping accidental titlecase common words unchanged unless another nearby dictionary match provides peer support.
- Disabled Whisper dictionary prompt hinting so custom dictionary behavior is owned by shared post-transcription matching instead of upstream prompt bias.
- Added shared-engine coverage for random stylized dictionary entries against ordinary titlecase words and the structural-context peer-support guard.

### Notes

- `1.0.19` bumps the tracked engine version for `KeyVoxCore` to cover dictionary matcher titlecase hardening and Whisper prompt-hinting disablement used by shared dictation clients.

---

## [1.0.18] - 2026-07-01

Spoken terminal punctuation reference guard, dictionary matcher refinement, and deterministic variant context API.

### Includes

- Refined spoken terminal punctuation eligibility so short verb phrases with explicit trailing punctuation can convert spoken commands such as `exclamation point` while punctuation-word references after verbs stay unchanged.
- Extended spoken terminal punctuation eligibility for narrow determiner back-reference phrases such as `fan of that question mark.` while keeping protected determiner reference edges unchanged.
- Restored lexical-class-based verb guarding for punctuation-word references without relying on a fixed reference-verb word list.
- Prevented dictionary matching from replacing known longer titlecase names with shorter stylized dictionary entries on weak text evidence.
- Exposed raw text, base text, base deterministic settings, and all deterministic paragraph/list variants to the shared output transformation hook so Vibes can choose from package-owned deterministic outputs without changing core list formatting behavior.
- Made deterministic text variants explicitly constructible across package boundaries so shared clients and tests can pass Core-owned deterministic variants into downstream package integrations.
- Added shared-engine coverage for the short verb phrase conversion path, determiner back-reference conversion, protected determiner edges, broader verb-shaped punctuation-word references, known-name dictionary preservation, deterministic variant context passed to output transformation, and cross-package deterministic variant construction.

### Notes

- `1.0.18` bumps the tracked engine version for `KeyVoxCore` to cover the spoken terminal punctuation reference guard, dictionary matcher refinements, and deterministic variant context API used by shared dictation clients.

---

## [1.0.17] - 2026-06-02

Terminal spoken punctuation boundary refinement.

### Includes

- Clarified the short leading reference guard for spoken terminal punctuation normalization so the boundary check directly expresses the exact two-token context it protects.

### Notes

- `1.0.17` bumps the tracked engine version for `KeyVoxCore` to cover the terminal spoken punctuation boundary refinement used by shared dictation clients.

---

## [1.0.16] - 2026-06-01

Spoken terminal punctuation normalization for shared dictation cleanup.

### Includes

- Added linguistic-token-based normalization for terminal spoken punctuation commands so dictated `question mark`, `exclamation point`, and `exclamation mark` can become `?` and `!` when they function as sentence-ending punctuation.
- Supported repeated terminal command sequences such as doubled punctuation and mixed `?!` or `!?` ordering while preserving the original command order.
- Ignored surrounding punctuation around spoken terminal commands so trailing or wrapping punctuation does not prevent the intended terminal symbol from being emitted.
- Kept ordinary references to punctuation wording unchanged by using token context and lexical-class checks before converting ambiguous phrases.
- Wired spoken terminal punctuation normalization into shared transcription post-processing before terminal time punctuation and caps handling.
- Added shared-engine coverage for supported terminal commands, repeated command sequences, punctuation-wrapped commands, clause-ending commands, and ordinary-reference false positives.

### Notes

- `1.0.16` bumps the tracked engine version for `KeyVoxCore` to cover spoken terminal punctuation normalization used by shared dictation clients.

---

## [1.0.15] - 2026-05-31

Uppercase reaction-token normalization for dictation cleanup.

### Includes

- Added `LaughterNormalizer` handling for uppercase reaction tokens so `LOL`, `LMAO`, `LMFAO`, `OMG`, and `WTF` normalize to lowercase forms.
- Added shared-engine coverage for the lowercase reaction-token normalization path.

### Notes

- `1.0.15` bumps the tracked engine version for `KeyVoxCore` to cover reaction-token casing cleanup used by shared dictation clients.

---

## [1.0.14] - 2026-05-30

Whisper retry recovery for trailing words left out of long captures.

### Includes

- Added trailing-audio detection so Whisper retries long captures when speech-like audio remains after the final decoded segment.
- Updated retry selection so a trailing-cutoff retry can keep even a single recovered final word while preserving the stricter threshold for other retry paths.
- Split Whisper retry heuristics out of the chunk transcription core so retry rules stay separate from transcription flow.
- Added shared-engine coverage for trailing cutoff detection, silent trailing audio rejection, likely-no-speech rejection, and single-word retry recovery.

### Notes

- `1.0.14` bumps the tracked engine version for `KeyVoxCore` to cover Whisper trailing-word recovery used by shared dictation clients.

---

## [1.0.13] - 2026-05-29

Audio-derived paragraph variants for deterministic dictation state.

### Includes

- Extended `TranscriptionProviderResult` so providers can return selected text plus preserved paragraph-on and inline text from the same audio boundary evidence.
- Updated Whisper and Parakeet assembly to compute both paragraph and inline forms before post-processing so later deterministic paragraph toggles can use the captured audio-derived variant.
- Updated `DictationPipeline` deterministic variants so paragraph-on states use preserved paragraph text and paragraph-off states use preserved inline text while list variants still flow through shared post-processing.
- Updated deterministic list variants to honor the configured list render mode so list reapply can preserve multiline list boundaries when Paragraphs is off.
- Added pipeline result access to the selected post-transform text before Caps Lock casing is applied so app clients can persist reversible keyboard display transforms without reprocessing dictation.
- Added shared-engine coverage for provider paragraph/inline assembly parity and pipeline deterministic paragraph variants when Paragraphs starts enabled or disabled.

### Notes

- `1.0.13` bumps the tracked engine version for `KeyVoxCore` to cover audio-derived paragraph variants and pre-Caps selected output access used by iOS keyboard deterministic long-press changes while preserving the selected dictation output contract for both app clients.

---

## [1.0.12] - 2026-05-22

Shared address-number protection and pipeline cleanup for dictation post-processing.

### Includes

- Protected address detector ranges during thousands grouping so address numbers such as `1152 North Washington Street` stay ungrouped while nearby quantities can still receive separators.
- Removed the second dictionary normalization pass after Vibes style output transformation so dictionary correction remains owned by the base dictation post-processing pass.
- Added shared-engine coverage for address numbers near ordinary grouped quantities and transformed Vibes output that must not receive dictionary correction after rewrite.

### Notes

- `1.0.12` bumps the tracked engine version for `KeyVoxCore` to cover shared address-number grouping protection and post-transform dictionary ownership used by both app clients.

---

## [1.0.11] - 2026-05-20

Shared dictionary matching refinements for stylized product phrases.

### Includes

- Removed built-in alias variants from the package-owned `KeyVox`, `KeyVox Speak`, and `KeyVox Vibes` dictionary entries so they use the same canonical matching path as user entries.
- Added shared matcher evidence for two-token stylized dictionary entries when the trailing token matches exactly and the leading token is a near miss.
- Reapplied dictionary normalization after output transformation so transformed text can still be corrected before casing and paste.
- Added shared-engine coverage for `Kivok Speak` recovery through the dictation pipeline.

### Notes

- `1.0.11` bumps the tracked engine version for `KeyVoxCore` to cover shared dictionary matching behavior used by both app clients.

---

## [1.0.10] - 2026-05-17

Shared spoken-year and quantity normalization refinements for dictation cleanup.

### Includes

- Updated spoken quantity normalization so plausible spoken year references stay ungrouped when the surrounding lexical context indicates a year.
- Kept nearby spoken quantities eligible for thousands separators when the surrounding lexical context indicates an amount.
- Tightened spoken number span selection so ignored trailing tokens are not consumed when adjacent spoken number phrases are normalized.
- Added shared-engine regression coverage for spoken year references, filler-adjacent spoken years, adjacent spoken years, and nearby spoken quantities.

### Notes

- `1.0.10` bumps the tracked engine version for `KeyVoxCore` to cover shared spoken year and quantity normalization behavior used by both app clients.

---

## [1.0.9] - 2026-05-11

Shared transcription artifact repair for provider-censored output.

### Includes

- Added a focused post-processing normalizer that repairs observed leading-f asterisk censorship artifacts before downstream time, email, website, capitalization, and punctuation finishers run.
- Wired the repair into `TranscriptionPostProcessor` so both macOS and iOS dictation clients receive the same canonical base text.
- Added shared-engine regression coverage for the observed double-asterisk and triple-asterisk output shapes.

### Notes

- `1.0.9` bumps the tracked engine version for `KeyVoxCore` to cover the shared provider-artifact repair used by both app clients.

---

## [1.0.8] - 2026-05-05

Removed Parakeet dictionary prompt forwarding from the shared service layer.

### Includes

- Updated `ParakeetService` so shared dictionary hint prompt updates are ignored for Parakeet instead of being forwarded into the Parakeet decoder.
- Simplified Parakeet warmup and model loading so Core no longer captures or passes prompt text into `KeyVoxParakeet`.
- Kept the shared dictation provider API intact while leaving dictionary correction to the existing post-transcription matcher path.
- Updated Parakeet service coverage for the prompt-free loader shape.

### Notes

- `1.0.8` bumps the tracked engine version for `KeyVoxCore` to cover the shared-service side of removing unsupported Parakeet prompt hinting while preserving dictionary matching.

## [1.0.7] - 2026-05-04

List parsing and built-in dictionary refinements for shared dictation.

### Includes

- Updated shared list detection to keep localized spoken decimal/version phrases inline instead of treating adjacent number words as list markers.
- Updated spoken-number marker parsing so compound quantity phrases stay intact when a later number word is part of the same localized integer.
- Added `KeyVox Vibes` as a package-owned built-in dictionary entry with observed alias variants, including prompt-hint coverage alongside existing built-in product names.
- Quieted shared DEBUG post-processing logs during deterministic variant generation while preserving normal live pipeline observability.

### Notes

- `1.0.7` bumps the tracked engine version for `KeyVoxCore` to cover shared list false-positive fixes, the `KeyVox Vibes` built-in dictionary entry, and deterministic-variant logging behavior used by both app clients.

## [1.0.6] - 2026-04-25

Built-in app and product dictionary handling for shared dictation.

### Includes

- Added package-owned hidden dictionary entries for `KeyVox` and `KeyVox Speak` so both app clients can correct the app and product names without requiring visible user dictionary entries.
- Added built-in alias matching for observed app-name variants such as `Kivok`, `Kivox`, and `Keyvox`, while preserving canonical `KeyVox` and `KeyVox Speak` output.
- Centralized dictionary hint prompt construction in `KeyVoxCore`, including de-duplication when a user already has a matching canonical dictionary entry.
- Moved dictionary prompt refresh ownership into the shared dictation pipeline so app clients provide audio eligibility while the package owns effective dictionary availability and prompt content.
- Tightened stylized split-join matching so fuzzy plural phrases like `key vocals` do not overcorrect to the built-in brand name, while possessive split forms like `key vox's` still normalize correctly.
- Updated adjacent-titlecase safety handling so built-in brand aliases followed by sentence punctuation are not blocked by titlecase words at the start of the next sentence.

### Notes

- `1.0.6` bumps the tracked engine version for `KeyVoxCore` to cover the shared built-in dictionary and prompt ownership behavior used by both app clients.

## [1.0.5] - 2026-04-16

Month-led year preservation for numeric grouping.

### Includes

- Updated shared numeric grouping to keep four-digit year references ungrouped when they follow full calendar month names, such as `November 2025`.
- Preserved existing thousands grouping for nearby four-digit quantities in the same transcription output.

### Notes

- `1.0.5` bumps the tracked engine version for `KeyVoxCore` to cover the shared month-led year preservation fix used by both app clients.

## [1.0.4] - 2026-04-14

Shared Parakeet no-speech handling refinements for short cue-like hallucinations.

### Includes

- Updated `ParakeetService` to preserve and filter full segment metadata across chunk assembly so likely no-speech trailing segments can be dropped before the final transcription is assembled.
- Added shared debug observability for dropped trailing segments, decoded utterance duration, and average decoder no-speech probability to make Parakeet no-speech misses easier to diagnose from package logs.
- Switched the shared Parakeet no-speech gate to use decoded utterance span rather than total captured audio length, which keeps transcription padding and late tail frames from falsely stretching short hallucinated output into confirmed speech.
- Expanded shared-engine regression coverage for padded short captures, trailing `Yeah.`-style tails, short multiword speech preservation, and the updated short single-word confidence boundary.

### Notes

- `1.0.4` bumps the tracked engine version for `KeyVoxCore` to cover the shared Parakeet no-speech handling refinements used by both app clients.

## [1.0.3] - 2026-04-12

Improved shared dictation model lifecycle observability for provider switching.

### Includes

- Added symmetric debug unload logging for `ParakeetService` so shared model teardown is visible alongside the existing Whisper unload path.
- Covered the explicit unload path and the stale-warmup cleanup paths so the shared engine logs when Parakeet is actually released from memory.

### Notes

- `1.0.3` bumps the tracked engine version for `KeyVoxCore` to cover the shared Parakeet lifecycle observability improvement used by both app clients.

## [1.0.2] - 2026-04-09

Version-separator list parsing fix for spoken semantic-version prose.

### Includes

- Updated shared list detection to stop treating spoken version separators like `point zero point` as list cadence inside ordinary prose.
- Made the version-separator gap heuristic language-aware so non-English transcriptions can still avoid the same false positive path.
- Added shared-engine regression coverage for English and Spanish spoken version prose that should remain non-list text.

### Notes

- `1.0.2` bumps the tracked engine version for `KeyVoxCore` to cover the shared spoken-version list-detection fix used by both app clients.

## [1.0.1] - 2026-04-05

Parakeet no-speech confirmation gate for short low-confidence one-shot output.

### Includes

- Added shared Parakeet utterance-gating behavior so brief low-confidence one-shot output is treated as likely no-speech before it reaches the dictation pipeline.
- Updated `ParakeetService` to apply the new gate using transcribed segment confidence and captured audio duration instead of trusting every non-empty Parakeet decode.
- Added shared-engine regression coverage for the `Yeah.`-style short low-confidence result shape while preserving higher-confidence short speech.

### Notes

- `1.0.1` bumps the tracked engine version for `KeyVoxCore` to cover the shared Parakeet no-speech confirmation behavior used by both app clients.

## [1.0.0] - 2026-03-30

Baseline tracked release of the shared KeyVox engine package.

This entry establishes the first explicit package version for `KeyVoxCore` and marks the current shared dictation engine behavior as the starting point for future package-level release tracking inside the monorepo.

### Includes

- Shared dictation pipeline orchestration through `DictationPipeline`, including transcription handoff, post-processing, no-speech handling, and final text delivery boundaries.
- Shared Whisper-backed and Parakeet-backed service integration owned inside the package, including model lifecycle, warmup, unload, and active-provider routing behavior.
- Deterministic transcription post-processing covering dictionary correction, list formatting, punctuation and whitespace cleanup, capitalization, website and email normalization, time normalization, math normalization, and related text cleanup passes.
- Package-owned dictionary persistence, matching, correction, prompt-hint generation, and supporting scoring and phonetic helpers.
- Shared list detection, list rendering, trailing split handling, and formatting support for spoken structured text.
- Shared audio helpers for chunking, silence heuristics, audio signal metrics, and post-processing support used by dictation flows.
- Bundled pronunciation resources, package-owned resource loading, and supporting pronunciation and replacement-scoring behavior.
- Package-focused regression coverage for the shared engine layer.

### Notes

- `1.0.0` is the baseline release-tracking point for `KeyVoxCore`; this changelog does not attempt to reconstruct earlier internal package history before explicit package versioning was introduced.
- Future entries should describe meaningful shared engine behavior changes, fixes, and additions that affect what shipped inside KeyVox app builds.
