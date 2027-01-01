# Changelog

All notable changes to `KeyVoxStyleRewrite` will be documented in this file.

The format loosely follows Keep a Changelog and the package uses semantic versioning for internal style rewrite tracking within the KeyVox monorepo.

---

## [1.3.0] - 2027-01-01

Rewrites keep the words of the user's dictionary the way the user spelled them, and Chill no longer splits names and addresses at a period.

### Includes

- Added `dictionaryEntries` to `TextTransformRequest` and `StyleRewriteDictationConfiguration`, so the repair of a rewrite knows the user's dictionary. The entries are not part of the prompt.
- Wrote a dictated entry the way the user spelled it when a rewrite changes its capitals, splits or joins its words, puts a comma inside it, writes its number words as digits, puts a sign in place of one of its words, or adds a letter to it.
- Left entries out when the rewrite removed them or replaced them with other words, and kept plural and possessive endings.
- Left ordinary words of a rewrite alone when they only look like an entry, such as a word that had its capital from the start of a sentence, or a known word with one letter more.
- Used the longest entry when several overlap, and kept the sentence mark, spaces, and quotes around an entry.
- Kept the marks inside an entry together in Chill, which still writes entries in lowercase and without apostrophes.
- Kept file names, web addresses, product names, and abbreviations with a period in one piece in Chill, whether or not they are dictionary entries.

### Notes

- `1.3.0` tracks keeping dictionary words, and names with a period, in rewrites.

---

## [1.2.1] - 2026-12-27

Rewrites keep every passage of the dictation, and repairing a rewrite takes a small fraction of the time and leaves numbers, prices, and commas alone when the model already wrote them correctly.

### Includes

- Compared every rewrite with the dictation to find long stretches the model skipped, without mistaking removed fillers, stutters, corrections, or a spoken number written as digits for a loss.
- Rewrote only the skipped stretch once more in the same style, and put back the dictated words when that attempt fails or skips again.
- Joined the restored stretch with the dictated punctuation, capitals, spacing, and paragraph breaks.
- Kept a restored stretch from starting or ending inside an amount, and kept the currency symbol or list marker of the words after it.
- Kept the day of a date next to a restored stretch, and the first words of a stretch when the sentence after it was rewritten too.
- Kept dates, heights, clock times, and room or road numbers in digits, and large amounts with their scale word when one was dictated.
- Read times said by their distance to the hour, noon, or midnight, and stopped mixing those words with the rewritten time.
- Read an amount said with an article, such as one that starts with a hundred, as one number.
- Kept the corrected number when the speaker replaced one number with another, and the first one when the speaker turned the second down.
- Left whole pound amounts the way the model wrote them, since the text cannot tell a price from a weight; pounds with pence still become a price.
- Stopped turning prices into times, adding up two amounts below a hundred that a conjunction joins, and mixing up a price with an address in the same sentence.
- Left the prices of a rewrite alone when one of them uses a scale word.
- Applied a scale said once for two amounts to both.
- Kept the comma the model wrote next to removed words unless the sentence clearly runs on without it.
- Joined a dictated price the model split into two prices.
- Kept the digits of a decimal said without its zero, and the numbered list the model made from spoken numbers.
- Stopped joining numbers into a version unless a spoken point or dot separates them, and left versions alone that are already right.
- Read a spoken decimal with every word of its whole part, so numbers above twenty stay in one piece.
- Kept a dictated sentence end after a percentage.
- Stopped a crash when a rewrite keeps none of the dictated words, and one with very large numbers.
- Looked up the word roles of a text once per repair instead of once per rule.
- Fixed money repair adding separate numbers together, such as a time followed by a price.
- Kept a currency the model added only on a number the dictation shows is money, and left a number that counts or names something plain.
- Added a list of words mostly used about money, cost, and worth, chosen by the definitions of WordNet 3.0, which tells whether a number said without its currency is a price.
- Wrote a number that loses its currency the way it was dictated, including a point in front of its digits and parts such as two thirds, and removed any country letters in front of the symbol.
- Left an amount the way the model wrote it when the dictated one can only be partly read.
- Wrote the dictated currency, said by its name, code, or sign, when the rewrite shows another one, without passing it on to an amount said with its own.
- Kept a currency code on the side of the amount it was dictated on, and stopped writing an amount twice when the model moved it to the other side.
- Read cents said after a currency code, and a smaller unit said with the name of its currency.
- Recognized dictated currency codes, more currency names, grand as thousands, and amounts that start with a point.
- Left a number said after a price separate from its cents when the rewrite shows both.
- Kept the prices of a range that says its scale once when the model wrote the scale out for both.
- Stopped taking digits of a dictated amount for a number the model invented.
- Put the dictated amount back in a price that keeps its currency.
- Read cents said right after a whole amount of money, and prices said the short way beside one with cents, unless the rewrite shows them as hundreds and keeps the other cents.
- Replaced only prices that were not dictated, after matching every other number in the rewrite.
- Recognized prices written with a magnitude, price ranges, fractions, and amounts said the short way.
- Read composite spoken amounts, including ones that start with an article, as one number.
- Fixed misplaced commas and currency symbols in repaired and grouped amounts.
- Added a grammar of spelled-out numbers, so the slow number formatter is only asked about phrases it may accept.
- Limited money repair to the text up to the last currency unit, and address repair to the places that follow an address number.
- Looked for addresses and clock times only in the words around a number, so long dictations with many times stay fast.
- Limited the readings tried for a long run of spoken numbers.
- Reduced the memory and time needed to match rewritten words with the original ones.
- Kept a time the model wrote with a colon when it was dictated with a point, unless a unit, a percent, a word about money, or a day shows that it is a decimal.
- Stopped writing a decimal after a preposition as a time.
- Restored the value of something, such as a measurement or a rate, and an amount of a unit that the model wrote as a time.
- Told times and decimals apart without the system date detector, and read number words, money words, and nouns the analyzer gives another role.
- Kept a clock time the speaker corrected, also when only its new hour was said.
- Gave the model a full hour without its minutes, which it corrects far more often, and wrote the minutes back afterwards.
- Rewrote two sentences once more, joined into one, when the model corrected a number in the first and still kept the correction in the second.
- Showed a longer example of each style with fillers, a correction, a repeated start, and a price.

### Notes

- `1.2.1` tracks restoring skipped passages, and faster rewrite repair that keeps correct edits and prices.

---

## [1.2.0] - 2026-11-11

The `None` style name, the style descriptions, and the English-only note are now translatable.

### Includes

- Made the `None` style name and every style description translatable through a package string catalog; the Polished, Casual, and Chill names stay as written.
- Added `StyleRewriteStyle.languageSupportNote` as the single source for the note that rewrite styles support English dictation only.
- Kept the example sentences and the model instructions in English.
- Added Latin American Spanish (`es-419`) beside Spain Spanish (`es`); the style wording reads the same in both.
- Added Canadian French (`fr-CA`) beside France French (`fr`); the wording reads the same in both.

### Notes

- `1.2.0` tracks translatable style wording.

---

## [1.1.0] - 2026-09-12

Vibes rewrite repair now uses shared, health-routed linguistic analysis across supported platforms.

### Includes

- Moved rewrite tokenization and lexical evidence behind the shared linguistic analyzer instead of directly depending on Apple language frameworks.
- Added analyzer injection so Apple clients retain native analysis while portable clients can supply the bundled portable implementation.
- Passed request language into the configured analyzer so a shared health router can select a matching portable provider when native evidence is unhealthy.
- Carried dictation language context through rewrite requests and saved utterance artifacts so initial and later style changes use the same language-aware analysis.
- Preserved currency-unit evidence when lemmas are unavailable and tightened ambiguous split-date handling without relying on example-specific vocabulary.
- Preserved source-backed ellipses through shared output repair for Casual, Polished, and Chill rewrites.

### Notes

- `1.1.0` adds backward-compatible portable linguistic routing while retaining the existing rewrite styles and model behavior.

---

## [1.0.13] - 2026-09-06

Deterministic dotted-time separator repair for Vibes rewrites.

### Includes

- Corrected observed Whisper dotted-time output in question-shaped sentences even when platform linguistic assets are unavailable.
- Preserved a time separator already corrected by the Vibes model instead of restoring the original dotted form.
- Treated unavailable iOS 27 lexical tagging as ambiguous evidence instead of decimal evidence so period-terminated Vibes time corrections are not reverted.
- Applied sentence-scoped detection so the correction works at any position in multi-sentence dictation, including immediately before one trailing spoken word.
- Preserved observed Whisper version numbers, decimals, and percentage decimals without hard-coded language vocabulary.
- Added regression coverage for the observed Whisper outputs and multi-sentence placement.

### Notes

- `1.0.13` bumps the tracked style rewrite package version for deterministic dotted-time correction while preserving decimal and version evidence.

---

## [1.0.12] - 2026-08-22

Money evidence boundary and unsupported-currency repair for Vibes rewrites.

### Includes

- Preserved mixed spoken and grouped money amounts as one source-backed value, including hundred-scale evidence followed by a comma-grouped thousands value.
- Repaired local model outputs that truncate, change, split, or leave mixed money evidence unformatted.
- Restricted split-money recombination to source evidence that was parsed as a mixed grouped magnitude, preserving separate same-currency facts across conjunctions.
- Preserved possessive determiners when formatting ordinary unformatted money evidence.
- Removed unsupported currency added to standalone magnitude wording, including occurrences beside valid currency evidence and at the beginning or end of text.
- Added package regression coverage for every observed corrupt output and permanent Casual and Polished live coverage using non-personal scenarios.

### Notes

- `1.0.12` bumps the tracked style rewrite package version for deterministic money evidence boundary and unsupported-currency preservation.

---

## [1.0.11] - 2026-07-12

Long-dictation output repair performance and main-thread responsiveness for Vibes rewrites.

### Includes

- Moved deterministic rewrite output repair away from the main actor so long Casual and Polished dictations no longer block overlay animation while repaired text is prepared.
- Prevented AP-style number repair from treating an entire long paragraph as one possible spelled-number phrase.
- Added fast number-token filtering, repeated-token caching, and bounded phrase candidates while continuing to repair every supported number occurrence across the dictation.
- Preserved connector-based hundreds, protected numeric contexts, ordinary AP-style number formatting, and existing factual number repair behavior.
- Added regression coverage for long prose containing a valid spoken number phrase.

### Notes

- `1.0.11` bumps the tracked style rewrite package version for responsive and bounded deterministic output repair during long Vibes dictations.

---

## [1.0.10] - 2026-07-03

Trailing number evidence repair, version evidence preservation, digit-sequence preservation, decimal money preservation, deterministic variant input selection, and number repair organization for Vibes rewrite output.

### Includes

- Restored source-backed trailing number evidence when a local model rewrite changes a final spoken value, including Casual cleanup output that truncated `thirty` to `3`.
- Kept AP-style formatting after factual repair so restored trailing values such as spoken thirty are emitted as `30`.
- Prevented AP-style number repair from collapsing separate nearby facts into one number while still preserving connector-based hundreds.
- Restored spoken digit sequences containing `oh` when a local model rewrite drops the zero digit, such as `one oh seven` becoming `17`.
- Restored source-backed multi-segment version numbers when local model rewrites mix spoken separators and numeric segments, including outputs such as `1.1 point 13`, `1 point 15`, and `16 point 15`.
- Preserved decimal money amounts from source dictation evidence so values such as `five point three dollars` are not repaired from `$5.3` down to `$3`.
- Added Vibes input variant selection so style rewrite callers can prefer deterministic no-list variants when source-backed version repair can recover the intended version number.
- Carried deterministic variants through style rewrite transform requests and used the selected variant as the model cleanup input while preserving the original base text for result comparison.
- Updated cleanup logging to report the actual model/repair input so selected deterministic variants are visible during Vibes diagnostics.
- Split number evidence output repair into focused decimal, changed, inserted, deleted, support, and run-analysis files under a dedicated repair folder.
- Added regression coverage for trailing changed-number evidence, separated video facts, spoken `oh` digit-sequence preservation, version separator repair, decimal money preservation, no-list variant selection, and transformer-level deterministic variant input in Vibes output repair.

### Notes

- `1.0.10` bumps the tracked style rewrite package version for deterministic trailing-number preservation, version evidence preservation, digit-sequence preservation, decimal money preservation, deterministic variant input selection, and the number evidence repair refactor.

---

## [1.0.9] - 2026-06-28

Decimal number evidence repair for Vibes rewrite output.

### Includes

- Repaired spoken decimal drift so model outputs such as `10`, `5`, `5 point 5`, and `5 points 5` restore source-backed decimals like `5.5`.
- Repaired fused prefix decimals such as `GPT56` to deterministic output like `GPT-5.6`, including start and end boundary cases.
- Preserved numeric fractional width from source evidence so values such as `5.05` are not collapsed to `5.5`.
- Added regression coverage for changed, truncated, pluralized, fused, and fractional-width decimal repair cases.

### Notes

- `1.0.9` bumps the tracked style rewrite package version for deterministic decimal evidence preservation across Vibes rewrites.

---

## [1.0.8] - 2026-06-12

Connector-based spoken number repair for Vibes output formatting.

### Includes

- Converted connector-based spoken hundreds such as seven hundred and fifty into one AP-style numeric value.
- Kept connector-number repair limited to number-token runs so surrounding dictation text is not parsed by the connector path.
- Added regression coverage for both spoken connector-number output and changed numeric output restored from source dictation evidence.

### Notes

- `1.0.8` bumps the tracked style rewrite package version for deterministic connector-number repair after local model rewrites.

---

## [1.0.7] - 2026-06-06

Money and number evidence repair for Polished alpha-027 rewrite validation.

### Includes

- Repaired multi-money amount drift when rewritten currency values no longer match spoken source amounts.
- Preserved comma-grouped source money amounts such as `$6,500` and `$1,500` during money fact repair.
- Parsed chunked spoken number phrases so source money evidence can recover values like five thousand twenty two dollars.
- Tightened currency-adjacent number repair so currency symbols only count when directly adjacent to the rewritten number.

### Notes

- `1.0.7` bumps the tracked style rewrite package version for deterministic money and number evidence preservation after local model rewrites.

---

## [1.0.6] - 2026-06-01

Terminal punctuation preservation for Vibes rewrite output repair.

### Includes

- Added deterministic terminal punctuation boundary repair so Vibes rewrites preserve source `!` and mixed `?!` punctuation when the model changes, drops, or simplifies those boundaries.
- Routed terminal punctuation repair through shared `OutputRepair` so Casual, Polished, and Chill all use the same source-backed correction path.
- Reapplied output repair after Chill heuristic formatting so lowercase cleanup cannot strip terminal punctuation that was proven by the source dictation.
- Preserved rewritten paragraph breaks when restoring source punctuation across sentence boundaries instead of collapsing separators to a single space.
- Added regression coverage for exclamation boundary restoration, terminal `!` restoration, mixed `?!` restoration, model drift from `!` to `?`, Chill heuristic preservation, and paragraph-break preservation.

### Notes

- `1.0.6` bumps the tracked style rewrite package version for deterministic terminal punctuation preservation across Vibes rewrites.

---

## [1.0.5] - 2026-05-29

Selected uncapped dictation artifact support for reversible keyboard Caps Lock transforms.

### Includes

- Added an optional selected uncapped text field to latest dictation artifacts so app clients can preserve the selected Vibes result before keyboard-level Caps Lock casing is applied.
- Kept artifact decoding backward compatible when older stored dictation artifacts do not include the selected uncapped text field.
- Updated artifact serialization coverage for the selected uncapped text field and legacy decode behavior.

### Notes

- `1.0.5` bumps the tracked style rewrite package version for the artifact schema addition used by keyboard-side Caps Lock reversal on selected Vibes output.

---

## [1.0.4] - 2026-05-25

Money output repair for redundant minor currency units after decimal amounts.

### Includes

- Removed redundant minor currency words when a Vibes rewrite already preserved the matching decimal money amount from source dictation evidence.
- Routed minor currency word matching through the shared currency unit source of truth, including simple plural normalization.
- Added regression coverage for decimal dollar-and-cent output followed by a duplicate cents unit.

### Notes

- `1.0.4` bumps the tracked style rewrite package version for deterministic money repair after local model rewrites.

---

## [1.0.3] - 2026-05-23

Spoken-list cue preservation for Vibes rewrite output repair.

### Includes

- Protected line-start ordered-list markers from AP-style low-number restoration and still restores ordinary low-number wording before list-introducing colons.
- Restored spoken-number list cues from raw dictation variants when Vibe rewriting flattens item markers.
- Preserved the original punctuation around restored spoken list cues across comma and period dictation variants.
- Restored original non-numeric wording when a Vibes rewrite inserts unsupported factual number evidence into an ambiguous source phrase.
- Added focused DEBUG visibility for local model output, repaired style output, and factual number evidence kept during output repair.

### Notes

- `1.0.3` bumps the tracked style rewrite package version for deterministic list marker and spoken-cue preservation across Vibes rewrites.

---

## [1.0.2] - 2026-05-23

Number-evidence repair refinements for model rewrite output.

### Includes

- Added unified number evidence repair for changed, deleted, and separator-drifted numeric values in rewritten text.
- Added repair for time and decimal separator drift so source evidence can restore `5:30` versus `5.30` style values correctly.
- Improved money fact repair so multi-token spoken number phrases are parsed through the shared number evidence path before currency units.
- Added dictation-model-specific style example text for Whisper and Parakeet while preserving the existing default example API.
- Updated Chill formatting so colon-separated numeric runs collapse consistently with the relaxed punctuation policy.

### Notes

- `1.0.2` bumps the tracked style rewrite package version for stronger deterministic numeric evidence preservation across Vibes rewrites.

---

## [1.0.1] - 2026-05-22

Factual-number repair and output repair organization for Vibes rewrites.

### Includes

- Added deterministic rewrite output repair for address numbers that are converted to time-shaped values, collapsed during local model rewriting, or drift in ordinal street contexts.
- Added factual money repair for split dollar-and-cent phrases, currency amount drift, and numeric money operands when the source dictation contains clear currency evidence.
- Added deleted-number evidence repair so low-number words removed by a rewrite can be restored when the surrounding text still aligns.
- Added AP-style spoken-number cleanup for ordinary low numbers while preserving protected numeric contexts such as time, money, percentages, addresses, decimals, and collapsed adjacent number evidence.
- Split output repair into focused modules for punctuation, AP-style numbers, address facts, deleted number evidence, money facts, and shared repair support.

### Notes

- `1.0.1` bumps the tracked style rewrite package version for deterministic output repair behavior and the output repair module split used by Vibes rewrites.

---

## [1.0.0] - 2026-04-29

Baseline tracked release of the KeyVox style rewrite package.

This entry establishes the first explicit package version for `KeyVoxStyleRewrite` and marks the current local-model style rewrite pipeline as the starting point for future package-level release tracking inside the monorepo.

### Includes

- Package-owned style rewrite request, result, timing, error, variant, and latest-utterance artifact models.
- Style identifiers and request configuration for None, Casual, Polished, and Chill.
- Local-model text transformation through injected chunk responders so app targets can provide the runtime implementation.
- Token-aware chunk planning with semantic-boundary preference, word-level fallback splitting, configurable response limits, and approximate counting fallback.
- Local model error mapping for missing models, load failures, prompt length failures, output truncation, generation failures, and cancellation.
- Prompt-leak fallback handling that preserves the post-processed base dictation text when generated output includes rewrite instructions.
- Output repair for protected meaningful token removals after local-model cleanup using token and gap analysis.
- Casual cleanup processing with punctuation repair and partial-fallback metadata.
- Chill processing that runs Casual cleanup first, then applies deterministic lowercase and limited-punctuation formatting.
- Chill preservation for email addresses, emoji, paragraph breaks, ordered lists, time and ratio colons, numeric hyphens, dates, phone numbers, percentages, and post-processed math symbols.
- Package regression coverage for style request construction, chunk planning, stitching, fallback behavior, repair behavior, artifact serialization, prompt-leak fallback, and Chill heuristic formatting.

### Notes

- `1.0.0` is the baseline release-tracking point for `KeyVoxStyleRewrite`; this changelog does not attempt to reconstruct earlier branch experiments before the package settled on the local-model implementation.
- Future entries should capture meaningful style identifiers, prompt/configuration changes, fallback policy changes, artifact schema changes, chunk-planning changes, repair behavior changes, Chill heuristic changes, and local model integration updates.
