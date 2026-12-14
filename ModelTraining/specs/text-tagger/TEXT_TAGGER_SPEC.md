# English dictation baseline, sound-alike candidates, training data, runtime and English model

Phase 1 measures both shipping Mac providers on 1,286 English dev recordings. The 215 test recordings have audio-checked references and provider captures for reference verification only. No test errors or scores enter this baseline.

## Sources and rights

[Source pins](../../datasets/text-tagger/sources.json) identify immutable revisions and SHA-256 digests. The [candidate manifest](../../datasets/text-tagger/clips.csv) identifies the source member, local split, selection, draw rank, panel batch, speaker key, YODAS2 interval in seconds and SHA-256 of each panel WAV. IDs refer to recordings, not transcript text. No audio, references, panel votes, teacher weights or individual provider outputs ship with this repository.

- [ESPnet YODAS2](https://huggingface.co/datasets/espnet/yodas2/blob/1b8ee741784192802c676d3a168eb5f6bbda5059/README.md), Li et al. The card distinguishes [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) original recordings from the [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) dataset. English `en000` audio only. Trimmed to continuous passages, without captions. For the original panel, spoken introductions identify the presenter of the SVG annotation demo (Loredana), the hosts of Heal Talk Tuesdays and Organic Health Revelations, John of Marketing by John, and Parker of Animoplex. The keys group appearances by speaker and video, including intervals whose introduction falls outside the excerpt.
- [VoxPopuli](https://huggingface.co/datasets/facebook/voxpopuli/blob/42f01879c780b4a2e90ec0b4f616c2ece526e4f1/README.md), Wang et al. [Dataset files](https://github.com/facebookresearch/voxpopuli#license) are CC0 1.0. No upstream code or pretrained models used. © European Union – Source: European Parliament. The [Legal Notice](https://www.europarl.europa.eu/legal-notice/en) permits commercial reuse with attribution and requires a source link for excerpts. Use the [English validation and training shards](https://huggingface.co/datasets/facebook/voxpopuli/tree/42f01879c780b4a2e90ec0b4f616c2ece526e4f1/en) pinned in the manifest. The manifest retains the plenary session, date, speech time and speaker ID. Use the complete supplied segments.
- [Google FLEURS](https://huggingface.co/datasets/google/fleurs/blob/70bb2e84b976b7e960aa89f1c648e09c59f894dd/README.md), Conneau et al., CC BY 4.0. The English US metadata publishes no speaker IDs. **Every FLEURS clip is dev-only**, regardless of upstream partition. Count clips and hours only. Cross-corpus identity for these anonymous readers cannot be established.

## Cohorts

| Source | Dev clips | Dev speakers | Dev hours | Test clips | Test speakers | Test hours |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| YODAS2 | 128 | 20 | 0.870111 | 3 | 2 | 0.023167 |
| VoxPopuli | 531 | 230 | 1.664294 | 212 | 23 | 0.632996 |
| FLEURS | 627 | Not published | 1.811289 | 0 | Not published | 0.000000 |
| Total | 1286 | 250 identified | 4.345694 | 215 | 25 identified | 0.656163 |

Hours use decoded frame counts before VAD. No identified speaker, source recording or WAV digest crosses splits. The test cohort is unchanged. Membership is frozen by the IDs below.

| Source | Random clips | Identified speakers | Hours | Words | Targeted clips | Identified speakers | Hours | Words |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| YODAS2 | 119 | 17 | 0.803917 | 6712 | 9 | 3 | 0.066194 | 539 |
| VoxPopuli | 352 | 164 | 1.035153 | 9735 | 179 | 118 | 0.629141 | 5867 |
| FLEURS | 272 | Not published | 0.718467 | 5567 | 355 | Not published | 1.092822 | 8613 |
| Total | 743 | 181 | 2.557536 | 22014 | 543 | 121 | 1.788158 | 15019 |

### Random selection for rates

Use only manifest rows marked `random` that passed the reference gate. The draw for each source uses no recognition errors or screening scores. Sort eligible entries by SHA-256 of the UTF-8 string `c8eafd55/<source>/<origin>/<start>`, using the prior baseline commit as seed. Use the manifest’s decimal seconds for YODAS2 and an empty start field otherwise. Take the first N entries. The one-based rank covers every draw, including rejected candidates. [Replay the draw](../../../Tools/KeyVoxEvalRunner/panel/sampling.py) from the source pins.

- FLEURS drew 360 of 3,603 readings of 4–26 seconds across all upstream partitions. Different readers can read the same prompt.
- VoxPopuli drew 500 of 8,653 gold training segments of 5–24 seconds with a positive speaker ID and nonempty prompt, excluding every reserved speaker.
- YODAS2 drew 510 of 612 nonoverlapping intervals. Screen spoken introductions only, never captions. From the original introduction pool, 23 of 27 additional possible presenters had a usable spoken credit. A further 153 introductions in English shards 7–9 supplied 14 credits, of which 11 recordings lasted at most 25 minutes. The new speaker keys link every passage to its credited presenter. These 34 presenters are distinct from the five original presenters. Use 100 ms frames, cutting between the quietest adjacent pair from 20.2 to 30 seconds after each start. Retain a final 20.2–30 second remainder. The initial draw took 360 of 431 intervals. Applying the same hash cutoff to the additional 181 intervals yielded 150 more. The selected intervals are the first 510 in the combined ranking.

Some clips already had panel evidence. The random draw independently selected 58 earlier FLEURS and five earlier VoxPopuli candidates, including 47 and four accepted clips respectively. Keep these in the random sample exactly once. They retain their original panel batches. Excluding them would preferentially discard difficult clips. All other prior dev candidates retain `targeted` selection. Held-out candidates use `heldout` without a draw rank.

### Targeted selection for shapes and test reservation

- YODAS2 started with 362 introductions screened for speaker evidence and 37 possible intervals. Preliminary listening excluded 21 for continuity and nine for unresolved wording or segmentation. The seven original candidates and 38 additional non-overlapping passages come from the same five identified presenters. Each interval lasts 20–60 seconds.
- VoxPopuli validation supplied 1,753 rows, including 224 without usable speaker IDs. The original draw took one gold segment per identified speaker, 7–22 seconds, preferring multiple periods then duration closest to 13 seconds. Sorting by SHA-256 of speaker ID and reserving every third speaker assigned 47 speakers to dev and 23 to test. Expansion kept those assignments, added gold segments from the validation speakers and used additional identified speakers from training shards only for dev. The 361 additional test segments came from the reserved speakers before any output checks. Six had empty upstream prompts and required transcription from audio alone.
- FLEURS started with the first 16 distinct upstream dev prompt IDs with 7–15 second readings. The expanded pool uses 4–26 second readings from all three upstream partitions. All stay in local dev.
- For additional dev readings and speeches, screen provisional alignments to source transcripts for word-count changes, similar spelling or pronunciation and possible false splits. The screen used the shipping engines. For extra VoxPopuli training shards it used Parakeet first, followed by both providers for panel candidates. Later draws used Astra's first transcript as a candidate for independent audio verification after excluding 247 preliminary unresolved clips (128 FLEURS and 119 VoxPopuli). Only recordings submitted to both listeners enter the table.

| Source and selection | Candidates | Continuity | Unresolved | Disagreement | Text | Accepted |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| YODAS2 random | 510 | 218 | 120 | 49 | 4 | 119 |
| YODAS2 targeted | 28 | 10 | 4 | 5 | 0 | 9 |
| YODAS2 test | 17 | 7 | 1 | 5 | 1 | 3 |
| VoxPopuli random | 500 | 0 | 137 | 4 | 7 | 352 |
| VoxPopuli targeted | 288 | 0 | 91 | 14 | 4 | 179 |
| VoxPopuli test | 384 | 0 | 127 | 43 | 2 | 212 |
| FLEURS random | 360 | 0 | 72 | 11 | 5 | 272 |
| FLEURS targeted | 515 | 0 | 67 | 69 | 24 | 355 |

Exclusions are mutually exclusive in table order. Continuity covers music, cuts or multiple speakers on YODAS2. Unresolved covers uncertain words or segmentation. Disagreement means different normalized word sequences. Text means the reference lacked unanimous text approval.

### Reference gate

Two separate listening sessions check words and segmentation in context and replay sound-alikes. They transcribe YODAS2 from scratch and check available candidates for the other recordings. Require both to resolve all words and agree after case folding and apostrophe normalization. Three separate text sessions compare the first listener’s rendering with both raw transcripts. Require three affirmative votes, allowing harmless style variation outside the target fixes. Text votes cannot resolve uncertain speech.

GPT-6.3 Astra supplied the first listen and first text vote. Claude supplied a text vote only. Gemini 4 Neon supplied the second listen or second text vote for the batches below. When Gemini reached its quota, fresh Astra sessions took over the remaining checks and revised judgments without access to other votes. All new random batches use two separate Astra sessions for listening and for the first two text votes. Those checks have less model diversity. The same agreement rules apply throughout.

| Stage | Batches with Gemini | Batches with a second Astra session |
| --- | --- | --- |
| Listening | base, long, dev01–dev10, held0–held3, moreheld0–moreheld3 | dev11–dev14, moreheld4–moreheld5, randF, randV, randY, randY2 |
| Reference text | base, long, dev01–dev08, held0–held3, moreheld0–moreheld1 | dev09–dev14, moreheld2–moreheld5, randF, randV, randY, randY2 |
| Dev errors | base, long | dev01–dev14, randF, randV, randY, randY2 |

## Measurement

The [Mac CLI](../../../Tools/KeyVoxEvalRunner/README.md) decodes the same WAV for both shipping services. Whisper Base loaded its Core ML encoder. Parakeet used the catalog's Core ML v3 EncoderInt4, decoder, preprocessor and JointDecisionv3. The runner preserves paragraphs, inline output, raw UTF-16 seam offsets and language metadata. It processes paragraph output with the Mac health-routed analyzer, no personal dictionary or hints, multiline lists and no Caps Lock.

[Mac onboarding](../../../macOS/Views/Onboarding/OnboardingView.swift) stores the selected dictation language. The [service registry](../../../macOS/App/AppServiceRegistry.swift) calls `updateLanguage` with that setting. The runner now uses the same setter with English (`en`). On the original 31 dev clips, automatic detection returned 24 English and seven other language codes. Selecting English returned 31 English codes. On the full dev set Whisper returned English on all 1,286 clips and Parakeet supplied no language code.

Unchanged words and boundaries are keep decisions. The unchanged sound-alike span is the original sequence. Neither contributes an error. The unit is one verified error in today's processed text. Match Unicode letters and digits with internal apostrophes, ignoring case for alignment. Minimize word edits, preferring more exact matches on ties. The three panelists independently judge the resulting candidates in context. Count only unanimous positives. This conservative count omits disputed labels and errors without a usable alignment.

- **Boundary** counts a false sentence ending. Map back to the original paragraph text. A double newline denotes a seam. Otherwise it is in-chunk. The intended gap determines `remove` or `replace_with_comma`. When the following word differs, use the neighboring matches to locate the reference span and require unanimous agreement on the repair. Skip ellipses and genuine endings.
- **Casing** counts an aligned word with incorrect case. Record its intended action as `lowercase`, `capitalized` or `all_caps`. A false split and wrong case can co-occur. Exclude mixed-case targets and words after ellipses.
- **Sound-alike** counts a whole substituted sequence with the same or nearly the same pronunciation. Store both word arrays, zero-based start indices and exact lengths. Empty sides, numeric rendering, spelling styles and unrelated recognition errors do not count. Each unequal-length phrase counts once. Directions run from heard to intended.

## English dev results

Across both dev groups, 4,670 proposals yielded 2,352 unanimous errors on 796 distinct clips. The panel split on 1,160 proposals and rejected 1,158 unanimously. Each batch carries a SHA-256 digest of its evidence. Replaying saved ballots against rebuilt sources and original captures reproduced every counted span. On the original 594 dev clips a second pass changed Whisper casing on two clips. Parakeet reproduced all 594 outputs. All tables use the first English-selected captures.

### Calibration rates from random clips only

Use these frequencies for synthetic errors. Each cell reports **errors / affected clips · errors per 1,000 reference words · percentage of clips affected**. The denominators include all 743 accepted random clips and 22,014 reference words, including clips with no errors. One phrase substitution counts once. A clip can contribute to multiple fixes.

| Random dev | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| False sentence split | 76 / 66 · 3.45 ± 0.87 · 8.88% ± 2.12 pp | 44 / 36 · 2.00 ± 0.66 · 4.85% ± 1.51 pp |
| Wrong case | 276 / 166 · 12.54 ± 2.19 · 22.34% ± 3.33 pp | 214 / 138 · 9.72 ± 1.75 · 18.57% ± 2.92 pp |
| Sound-alike | 266 / 193 · 12.08 ± 2.04 · 25.98% ± 3.40 pp | 186 / 136 · 8.45 ± 1.97 · 18.30% ± 3.05 pp |

The precision goal is a 95% margin within five percentage points (pp) for each provider and fix on the pooled affected-clip rate. The ± values are approximate 95% margins, holding each source’s share of the corresponding denominator fixed. Within each source, group by identified speaker or by recording for anonymous FLEURS. For each group, subtract the source rate times its denominator from its error or affected-clip count. Sum squared residuals within each source, multiply by the group count divided by one less than that count, then sum across sources. Multiply the square root by 1.96 and divide by the pooled denominator before scaling. These margins apply to the pooled rates. The estimates describe this mix of verified English recordings. They cannot account for unidentified repeat readers, reference exclusions or differences from everyday dictation.

### Error shapes from targeted clips only

The 543 targeted clips favor difficult word sequences and pauses. Use their conditional shares for shapes only. Each cell gives **errors / affected utterances**. Percentages use the provider’s total for that fix unless otherwise specified. Both providers have at least 24 verified errors per fix and per sound-alike direction.

| Fix | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| False sentence split | 113 / 96 | 90 / 76 |
| Wrong case | 277 / 161 | 212 / 147 |
| Sound-alike | 356 / 261 | 242 / 193 |

| Split breakdown | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| At paragraph seam | 54 / 45 (47.8%) | 64 / 56 (71.1%) |
| In chunk | 59 / 55 (52.2%) | 26 / 23 (28.9%) |
| Remove | 47 / 42 (41.6%) | 52 / 49 (57.8%) |
| Replace with comma | 66 / 60 (58.4%) | 38 / 34 (42.2%) |

Whisper recorded 66 raw paragraph seams on 54 targeted clips. Parakeet recorded 76 on 65. Location and repair describe the same split errors.

| Intended case | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| Lowercase | 155 / 107 (56.0%) | 154 / 118 (72.6%) |
| Capitalized | 121 / 65 (43.7%) | 58 / 36 (27.4%) |
| All caps | 1 / 1 (0.4%) | 0 / 0 (0.0%) |

| Heard → intended words | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| One → one | 165 / 127 (46.3%) | 118 / 101 (48.8%) |
| One → many | 62 / 61 (17.4%) | 42 / 41 (17.4%) |
| Many → one | 70 / 66 (19.7%) | 50 / 50 (20.7%) |
| Many → many | 59 / 56 (16.6%) | 32 / 32 (13.2%) |

For the length pairs below, each percentage uses the corresponding direction as denominator. The local `errors.json` retains the complete aligned spans and selection.

| Phrase lengths | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| 1 → 2 | 60 / 59 (96.8%) | 40 / 39 (95.2%) |
| 1 → 3 | 2 / 2 (3.2%) | 2 / 2 (4.8%) |
| 2 → 1 | 64 / 61 (91.4%) | 50 / 50 (100.0%) |
| 2 → 2 | 33 / 31 (55.9%) | 22 / 22 (68.8%) |
| 2 → 3 | 7 / 7 (11.9%) | 3 / 3 (9.4%) |
| 2 → 4 | 1 / 1 (1.7%) | 0 / 0 (0.0%) |
| 3 → 1 | 6 / 6 (8.6%) | 0 / 0 (0.0%) |
| 3 → 2 | 9 / 9 (15.3%) | 5 / 5 (15.6%) |
| 3 → 3 | 4 / 4 (6.8%) | 2 / 2 (6.2%) |
| 4 → 3 | 1 / 1 (1.7%) | 0 / 0 (0.0%) |
| 4 → 4 | 2 / 2 (3.4%) | 0 / 0 (0.0%) |
| 5 → 2 | 1 / 1 (1.7%) | 0 / 0 (0.0%) |
| 6 → 3 | 1 / 1 (1.7%) | 0 / 0 (0.0%) |

## English sound-alike candidates

The [build](../../../Tools/Pronunciation/TextTagger/README.md) has a separate [source lock](../../../Tools/Pronunciation/TextTagger/sources.lock.json) and [licenses](../../../Tools/Pronunciation/TextTagger/LICENSES.md). It leaves the keyboard and package resources unchanged. The [table](../../datasets/text-tagger/sound-alike-groups-en.tsv) and [configuration](../../datasets/text-tagger/tagger_config.json) are build inputs. The configuration pins the SHA-256 of the UTF-8 TSV including its final newline. Schema 2 stores every distinct cased sequence once, with spaces between words. Sort UTF-8 keys by ASCII lowercase bytes, breaking ties by original bytes. A TSV record holds the first key of a block of up to 16,384 sequences and its Base85-encoded XZ payload. Each payload contains the little-endian two-byte block count, one alternative count per sequence, the remaining keys and the ranked target IDs. Each remaining key has a one-byte shared prefix length and a zero-terminated UTF-8 byte suffix. Target IDs are zero-based three-byte little-endian indices across the entire file. Zero alternatives mark target-only sequences. The unchanged sequence is implicit.

### Counts and exclusion

Use the full English Tatoeba export, reviewed English OASST2 and OASST1 ready messages, unique unquoted English Wikinews paragraphs and all 86 WildChat-4.8M shards. Remove duplicate OpenAssistant message IDs, deleted, synthetic and flagged messages. OASST2 covers all qualifying OASST1 IDs. Supplement the Wikinews snapshot with published articles from the Wikimedia archive. Both English user and assistant WildChat turns must be unquoted, unflagged and unredacted. Require uppercase sentence starts and terminal punctuation, rejecting repeated or misplaced sentence marks. Check for quotations across lines before splitting long turns, then recheck the assembled windows. Hash-distribute the original book text from all three Libriheavy training manifests before limiting books to 15% of accepted words.

Exclude two sources. [Global Voices](https://globalvoices.org/about/global-voices-attribution-policy/) licenses its own writing, but the OPUS archives flatten third-party captions into regular prose and the site’s post metadata does not establish original authorship for [partner articles](https://globalvoices.org/2016/07/01/the-achievement-epidemic-in-vietnam-schools/). The [European Parliament notice](https://www.europarl.europa.eu/legal-notice/en) requires item links for partial reproductions and does not resolve training rights. [Europarl](https://www.statmt.org/europarl/v10/README) has incomplete speaker metadata and session-local IDs, preventing reliable speaker exclusion.

Reject code and markup before collapsing document whitespace, URL and table patterns, non-English documents, missing sentence endings and uniformly lower- or upper-case sentences. Apple Natural Language supplies document language and sentence boundaries. Join adjacent sentences within one document, at most eight per window and 5–180 words. Use Phase 1 words for leakage checks. For matching, canonicalize curly apostrophes and include dictionary-attested edge apostrophes outside paired quotes. Other punctuation and missing pronunciations break phrase runs. Apply the typing models’ English list patterns and all English HateCheck groups to words and windows. Deduplicate case-folded windows and exclude all 1,286 dev, 215 test and 30 keyboard regression references. Check short references as complete contiguous sequences. For longer references, compare minimum hashes of word 8-grams and check every remaining 8-gram against the reference index.

The 2,576,507 windows total 76,698,820 words, up from 26,302,684. Tatoeba supplies 1,730,206 windows, OpenAssistant 13,344, Wikinews 55,660, WildChat 662,777 and Libriheavy 114,520. WildChat contributes 47,434,514 words and Libriheavy 11,504,820. Independent comparison of word sequences found zero duplicates, shared 8-grams or complete short references. The local `english/windows.jsonl` SHA-256 is `d68c37e4b8502161a21395664b7572b3e484cf7c6a50e5e9900a8dcb0ef1d9e7`.

### Matching and dev split

Keep all distinct CMUdict readings of eligible English spellings including contractions. Phonetisaurus supplies 226,214 additional SCOWL pronunciations. The build keeps stressed ARPAbet locally. Use the trained Phonetisaurus model for missing English spellings before applying the frequency floor. Fold accents for prediction, retain the original casing and use dictionary letter names for all-capital initialisms outside CMUdict. Retry empty predictions with the first nonempty alternative. The supplement adds 181,987 readings. Of 394,082 distinct corpus surfaces, 18,614 numeric or mixed tokens and 7,237 outside the English spelling alphabet lack English readings. No eligible English spelling or table word lacks a pronunciation.

The index found 20,653,798 contiguous cased spans observed at least twice, including phrases longer than two words. The native index sorts word suffixes and extends only prefixes meeting the floor. It walks pronunciation branches in parallel, sharing paths at word boundaries. Python checks the resulting pairs against the complete rule and distance criteria.

The complete Phase 1 `random/errors.json` includes all 667 sound confusions from `expanded/errors.json` and 383 additional errors. Sort recording IDs by SHA-256 of `1829/<id>`. This is the first nonnegative seed that divides the errors equally by whole recording with at most one error difference per direction. Fit on the first 525 errors (281 recordings), reserve the other 525 (294 recordings). Both providers stay together. The 215 test clips contribute only to text exclusion.

### Frequent group audit

Three independent text checks covered the 50 most frequent word groups and 50 phrase groups of the compact trial build. They flagged stylized Unicode spellings, isolated accented characters, abbreviation readings and connected-speech reductions. Eight of 575 alternative tokens were styled forms or isolated accented letters. A repeat check found zero among 602 alternative tokens on the previous table and zero among 851 on the current table. All current top-group heard words have dictionary readings. Generated readings contribute 18 of 413 alternative word tokens and 75 of 438 alternative phrase tokens. Apply Unicode compatibility and single-character checks before indexing. Prefer attested variants for accent-folded spellings. When predicted phones lack a vowel, try dictionary letter names and exclude unsyllabic generated readings from matching. Stress alone never distinguishes matches. Pronounceable acronyms and context-dependent reductions remain ambiguous without additional evidence.

### Learning and ranking

Strip stress, merge AO with AA and concatenate all pronunciation variants in order. Exact matches need no rule. Derive phone-class edits from the fitting half only. Predict missing fitting spellings to learn classes without adding them to the corpus. Use the lowest-cost eligible changes by direction, contraction status and presence of unchanged sound on either side. A change consumes up to four phones per side. Two changes can share a copied run of at least two unchanged phones under that same limit. Pool single-phone changes seen at least twice across stream positions and word boundaries, retaining contraction status. Give pooled changes a quarter of one direct observation for ranking.

The generator uses weighted edit distance. An unrelated substitution costs 100. Vowels use height and backness, consonants use manner, place and voicing, and weak or duplicated sounds cost less to elide. The cutoff is 35 times the longer phone count, with a minimum allowance of 60. A single change with an unchanged anchor can pass on class evidence alone. The index searches 645 patterns, including the pooled ones. A five-fold check within the fitting recordings found 44 more near matches and one more outside the independent pronunciation threshold from pooling, before vocabulary and ranking limits.

Discard redundant matching outer words. Reserve the best exact match in the eight alternatives per span and rank the rest by frequency, class support, case agreement and phone cost. Keep the full ranking up to this limit. File size never filters candidates. Phase 4 measures the table with the actual model and tokenizer.

### Pronunciation audit

Independently align the unmerged, stress-free readings in order. An identical phone earns two points. Consonants with the same manner and vowels within two combined steps of height and backness earn one. Unmatched phones earn zero. Divide the best alignment score by the sum of both lengths. Across all readings, report identical sequences as exact, scores of at least two thirds as near and lower scores as outside. Use the saved predictor or dictionary letter names for missing spellings. The audit never changes the rules or table. Report unresolved errors separately. Keep every error in the coverage denominator. This text-based estimate can disagree with candidate generation and cannot establish what a speaker said.

### Table size and coverage

All 171,990 distinct table words have readings. There are 690,362 distinct spans of up to 13 words. The 630,660 heard sequences have 2,170,036 ranked alternatives, including 877,385 phrase-to-phrase alternatives. The readable local TSV takes 25,570,003 bytes. The shipped file takes 6,314,159 bytes and decodes to identical sequences in identical rank order. SHA-256 is `6b48268f163bfc1f0d92bf58e27958709bb9783eccbd90987e91d0cc05f40367`.

Count a hit only for a complete cased intended sequence in the decoded row after apostrophe normalization. Keep all 525 errors in each half. A local manifest binds the table hash to the rankings, corpus and pronunciation files. Scoring a frozen table creates its reserved report exclusively. Only fitting reports can be overwritten.

The previous table at `6b8854eb` applied a 500,000-byte limit and covered 159 of 525 reserved errors. It excluded 42 by size. The current build has no byte cutoff. Check observed cased spans first, then pronunciation availability, the frequency floor, surface eligibility, class evidence and the eight-alternative cap.

On the single reserved run, hits increased from 159 / 525 (30.29%) to 200 / 525 (38.10%). Of the 42 previously excluded by size, 33 are hits, seven fell outside the top eight and two missed the frequency floor in the refreshed corpus. One previous hit fell outside the top eight. Eligible pairs have both spans above the floor with usable readings.

| Heard → intended | Fitting hits | Previous held-out | Current held-out | Eligible held-out pairs | Held-out recordings |
| --- | ---: | ---: | ---: | ---: | ---: |
| One → one | 150 / 272 | 108 / 271 (39.85%) | 133 / 271 (49.08%) | 185 | 173 |
| One → many | 33 / 65 | 11 / 66 (16.67%) | 17 / 66 (25.76%) | 34 | 59 |
| Many → one | 56 / 123 | 39 / 123 (31.71%) | 46 / 123 (37.40%) | 55 | 93 |
| Many → many | 10 / 65 | 1 / 65 (1.54%) | 4 / 65 (6.15%) | 12 | 52 |

| First cause | Fitting | Previous held-out | Current held-out |
| --- | ---: | ---: | ---: |
| Unobserved phrase | 132 | 137 | 125 |
| Unobserved word | 103 | 104 | 98 |
| Missing pronunciation | 0 | 1 | 1 |
| Below floor | 7 | 10 | 15 |
| Outside learned rules | 13 | 61 | 64 |
| Eight-choice cap | 21 | 11 | 22 |
| File size | 0 | 42 | 0 |
| Total misses | 276 | 366 | 325 |

The corpus cannot supply absent or singleton sequences at a floor of two. The remaining missing reading involves a numeric token outside the spelling model. An eligible pair still needs an exact match or a bounded class edit supported by the fitting half and must rank in the first eight. For phrase-to-phrase errors, 53 lacked an observed phrase and eight fell outside the rules. These are measured limits of this build. The reserved half cannot supply new spellings or rules.

The independent pronunciation check found 90 exact, 371 near, 63 outside and one unresolved fitting error. Of the 63 outside, 36 were hits. On the reserved half, 88 were exact, 369 near, 66 outside and two unresolved. The hits included 43 exact, 129 near and 28 outside. Of the 64 errors outside the learned rules, 50 were near by the independent check and 14 were outside.

## English training data

The [training tools](../../../Tools/KeyVoxTextTaggerTraining/README.md) use the [pinned inputs](../../datasets/text-tagger/english.json) above. Europarl and Global Voices remain excluded. The [inventory](../../datasets/text-tagger/inventory.json) rechecks all 2,576,507 windows against 1,286 dev, 215 test and 30 keyboard references using literal normalized word tuples, including across adjacent windows of the same document. Zero duplicate windows, complete reference matches, short-reference matches or shared 8-grams. Corrupted text passes the same reference exclusion.

Train case-preserving SentencePiece Unigram on all 76,698,820 clean words. Preserve case and whitespace, with byte fallback. Reserve surplus pieces to apply both typing-model filters, then discard the lowest-scoring surplus multi-character pieces. The [tokenizer manifest](../../datasets/text-tagger/tokenizer.json) binds the local model to all 32,768 runtime IDs, types and scores in the 477,294-byte vocabulary.

### Calibration and replay

Use the full Phase 2 pool for the tokenizer, table and corpus statistics. The [selection](../../datasets/text-tagger/selection.json) resegments long windows within each document at sentence boundaries toward 29 words, keeps context for the longest substitution shapes, and samples by dev length band. Recheck references, deduplicate and cap book text at 15% of words. The [shard manifest](../../datasets/text-tagger/shards.json) covers all 2,397,865 selected windows (63,323,919 original words) plus 5,060 variants. Its 101 gzip JSONL shards contain 2,402,925 examples with 63,557,692 original and 63,642,782 heard words.

The [configuration](../../datasets/text-tagger/corruption.json) pools both providers. All 1,439 expanded errors occur in complete dev. Align processed labels back to raw engine words before allocating edits. Of 142 removals, 75 already have lowercase continuations in raw output, including 72 on paragraph seams. Another 18 of 181 comma repairs already have lowercase continuations. Preserve those forms when inserting the split. Exclude 31 random and 63 targeted casing corrections already satisfied in raw text. Keep genuine capitals, label induced capitals for lowercasing, mask ellipsis continuations and numeric words, and record paragraph seams outside the inline encoder input.

The exported model used the shards generated at `f5797043`. That allocation repeated 535 affected raw random provider recordings 336 times in each of ten partitions, then shuffled targeted split subtypes across casing requirements and repeated one supplemental allocation across partitions. Together these reduced casing labels from 1,542,240 to 1,508,426. Windows with one split, two casing errors and no substitution fell from 23,520 to 14,641. The counts below describe those actual shards, including 605,325 clean examples (25.19%).

New builds allocate targeted split subtypes separately for induced capitals, genuine capitals and already lowercase continuations. Combine the exact supplemental requests reserved by each partition. Before publishing, compare every emitted joint count with the repeated raw random templates. A separate rebuild matched all 51 combinations, including 1,542,240 casing labels and 23,520 windows with one split, two casing errors and no substitution. All 2,402,925 examples passed both replays and the overlap checks. The measured weights and their input manifest remain unchanged.

Training has a higher error density than random dev. Dev rates use the original processed labels over 44,028 reference words. Training rates use original clean words.

| Fix | Random errors | Training errors | Dev / 1,000 | Training / 1,000 |
| --- | ---: | ---: | ---: | ---: |
| Boundary | 120 | 403,200 | 2.726 | 6.344 |
| Casing | 490 | 1,508,426 | 11.129 | 23.733 |
| Sound-alike | 452 | 1,518,720 | 10.266 | 23.895 |

Reserve the random-only pairs 4 → 1 and 4 → 2 at 1/452 each. Allocate the rest by largest remainder from 598 targeted substitutions. Require the complete cased target in the table. Additional variants for 5 → 2 and 6 → 3 use 72 and two non-book originals respectively, drawing the largest available independent lowercase budgets first for the scarcest pairs. Keep clean examples when resolving duplicate inputs. Redraw the conflicting edit or relocate its whole combination to a clean window.

| Shape | Targeted dev (processed) | Training |
| --- | ---: | ---: |
| Remove / comma | 99 / 104 | 196,630 / 206,570 |
| Seam / in chunk | 118 / 85 | 234,380 / 168,820 |
| Lowercase / capitalized / all caps | 309 / 179 / 1 | 787,456 / 716,960 / 4,010 |
| 1 → 1 | 283 | 715,550 |
| 1 → 2 | 100 | 252,840 |
| 1 → 3 | 4 | 10,110 |
| 2 → 1 | 114 | 288,240 |
| 2 → 2 | 55 | 139,060 |
| 2 → 3 | 10 | 25,280 |
| 2 → 4 | 1 | 2,530 |
| 3 → 1 | 6 | 15,170 |
| 3 → 2 | 14 | 35,400 |
| 3 → 3 | 6 | 15,170 |
| 4 → 1 | 0 | 3,360 |
| 4 → 2 | 0 | 3,360 |
| 4 → 3 | 1 | 2,530 |
| 4 → 4 | 2 | 5,060 |
| 5 → 2 | 1 | 2,530 |
| 6 → 3 | 1 | 2,530 |

The [audit](../../datasets/text-tagger/calibration.json) reconstructs all 2,402,925 originals byte for byte from both inline and paragraph inputs. There are 102,112 windows with at least two later edits after a word-count change and 78,914,449 unchanged candidate spans. All inline inputs are distinct. Original and corrupted text passed the reference checks with zero complete matches or shared 8-grams.

### Synthetic and recorded contexts

Compare every 50th row per base shard (51,537 before and 47,960 after) with the 2,572 raw dev transcripts. Short windows under ten words fell from 53% to 1% (dev 1%). Windows with digits rose from 8% to 11% (13%), with commas from 31% to 69% (66%). Apostrophes fell from 34% to 26% (24%) and windows with at least half their words three letters or shorter from 33% to 17% (15%). Windows with at least three internal capitals remain less common at 28% versus 40%.

Exclude the 94 already correct raw forms from this casing profile. The original teacher’s misses are labeled errors without a correct winning action. Conflicts count its winning edits to a word, span or separator already aligned to the reference. Exclude other unverified proposals from this diagnostic. Each cell counts occurrences / opportunities, pooled across providers. The pause proxy uses only comma frequencies before and after adjacent words in clean text. No acoustic timing is available to the model.

| Context | Original synthetic | New synthetic | Dev errors | Teacher misses | Teacher conflicts |
| --- | ---: | ---: | ---: | ---: | ---: |
| Removal, at least six preceding unpunctuated words | 1,017 / 4,064 | 2,131 / 3,874 | 102 / 142 | 67 / 95 | 7 / 12 |
| Removal, smoothed comma tendency ≥ 0.1 | 1,099 / 4,064 | 2,478 / 3,874 | 98 / 142 | 71 / 95 | 8 / 12 |
| Comma, at least six preceding unpunctuated words | 1,766 / 4,390 | 2,163 / 4,234 | 135 / 181 | 96 / 137 | 27 / 37 |
| Lowercasing after terminal punctuation | 6,371 / 21,871 | 3,971 / 15,505 | 197 / 427 | 73 / 214 | 115 / 141 |
| Capitalization, ≥ 98% uppercase initials inside sentences | 7,244 / 12,804 | 2,223 / 14,483 | 5 / 455 | 3 / 401 | 0 / 78 |
| Table match, heard form ≥ 100,000 occurrences | 12,888 / 32,415 | 8,603 / 30,266 | 87 / 447 | 71 / 410 | 154 / 293 |
| Table match, same initial ignoring case | 18,980 / 32,415 | 22,373 / 30,266 | 350 / 447 | 329 / 410 | 146 / 293 |

The [weights](../../datasets/text-tagger/contexts.json) use smoothed aggregate feature ratios, temper their log sum by 0.7 and clamp it to ±5. No dev strings or individual confusion pairs enter the generator. The table diagnostic above ignores intervening punctuation. One match crosses punctuation, leaving 446 eligible errors out of 1,050. Of those, synthetic training covers 341 error occurrences with at least one matching positive example, up from 283. Whisper has 190 covered, 62 unseen and 370 ineligible errors. Parakeet has 151 covered, 43 unseen and 234 ineligible. All 604 ineligible errors remain in recall.

## English runtime

The [reference exporter](../../../Tools/KeyVoxTextTaggerRuntime/README.md) exports trained or random weights for [KeyVoxTextTagger](../../../Packages/KeyVoxTextTagger/README.md). The planned 128/384/1,024 shape needs 19,166,208 bytes before mapping the tokenizer or table. With a 20,000,000-byte total budget, maximize the smallest retained fraction of the three widths, favoring the wider trunk on ties. Embedding and intermediate widths are even and the six heads require a hidden width divisible by twelve. The selected shape uses 32,768 × 104 FP16 embeddings projected to width 324, six blocks with six 54-channel heads, RoPE, pre-RMSNorm and 840-channel SwiGLU. The 256-piece windows advance by 64 with a final window anchored at the end. Average each word's first and last pieces in the window with the widest context on both sides.

Append the eight-channel English profile before each head projection. For sound-alikes, fold contextual words in order, halving the previous state before each addition. Project to embedding width. Encode each candidate word independently with the same recurrence over its token embeddings, then fold words with a 0.75 multiplier. Divide the dot product by the square root of the embedding width. Add the learned margin only to the unchanged sequence. Random-weight verification uses 0.5 thresholds for all actions. The iOS app, the Transcription AU, macOS and the Android engine inject the tagger into [post-processing](../../../Packages/KeyVoxCore/README.md#dictationtexttagging), which tags each utterance once with locks from the owning normalizers.

Schema 3 pins the 14,353,548-byte W8A32 file, 477,294-byte tokenizer and 5,165,298-byte KVS2 index. The files map 19,996,140 bytes in total. Independent 96-key blocks replace the 11,057,375-byte KVS1 layout. Prefix sharing, exact case positions, relative IDs, repeated rank references and separate entropy-coded spelling and rank streams preserve all 630,660 heard keys and 2,170,036 alternatives. The exporter compares every decoded record against the TSV. The Swift decoder checks the corresponding logical digest in the parity suite.

### Random-weight verification

Release builds, one filtered training window with 40 words, 60 pieces and 57 candidate spans. Report median and nearest-rank p95 over 100 warm tag calls. Sample process heap in use and physical footprint relative to the pre-load baseline at 250 µs intervals through model load, five short calls, three 240-word calls and one 4,800-word call (7,200 pieces). MB are decimal. The iPhone host verified the bundle and distinct PID of the out-of-process Transcription AU. Dictation services stayed idle.

| Platform | Median ms | p95 ms | Peak heap MB | Footprint delta MB |
| --- | ---: | ---: | ---: | ---: |
| Limit | 20 | 40 | 8 | 30 (AU) |
| Mac (M2 Pro) | 6.30 | 11.16 | 6.47 | 5.37 |
| iPhone 18 Pro Simulator | 15.88 | 24.83 | 6.37 | 2.72 |
| iPhone 13 Pro AU | 9.32 | 9.53 | 4.43 | 1.72 |

Maximum absolute errors against CPU PyTorch 2.15.0 cover 46 projections (Accelerate, ARM64 NEON and scalar), both attention products and 4,022 logits and probabilities across the 40-word and 240-word samples and a word longer than a window. Leading fallback bytes belong to the first scalar, and each endpoint uses its own most balanced window when no window holds both. Android EngineBridge cross-compiled and linked for `aarch64-unknown-linux-android28`.

| Platform | GEMM | Logits | Probabilities |
| --- | ---: | ---: | ---: |
| Limit | 1e-5 | 1e-3 | 5e-4 |
| Mac | 2.32e-6 | 1.67e-6 | 2.98e-7 |
| Simulator | 2.32e-6 | 1.79e-6 | 6.56e-7 |

## English trained model

This section records the first shipped model (v1). [English model v2](#english-model-v2) replaces its weights and thresholds and keeps its tokenizer, table and runtime shape.

[Training and replay](../../../Tools/KeyVoxTextTaggerTraining/README.md) use the full [shard manifest](../../datasets/text-tagger/shards.json), SHA-256 `8ca98ba8db156b5fc198baeae1024508bcd1dad4673737e4d85e6ab90681b04c`. Every training pass includes all 2,402,925 rows and 63,642,782 heard words. No recordings, references or provider text supply gradient updates. The 215 test clips remain reserved.

- [mmBERT-small](https://huggingface.co/jhu-clsp/mmBERT-small/tree/abc32620dd4f6ab06f5fbe905dc25f310618e09f) is MIT licensed. Check the [file pins](../../../Tools/KeyVoxTextTaggerTraining/examples.py) and [credits](../../../THIRD_PARTY_NOTICES.md#english-dictation-tagger-sound-alike-table-and-tokenizer). Cache FP16 states at the first and last teacher token of each word after the last attention residual. Fine-tune the last MLP, its normalization and final normalization, profile, candidate embeddings, margin and all three projections. Save word and span logits from the finished teacher.
- The FP32 student has 10,900,945 parameters at the measured Phase 4 shape. Initialize the shared candidate/token table, profile and margin from the teacher. Optimize all tensors with 60% hard-label cross entropy and 40% temperature-scaled KL divergence at 1.5. Mask inactive labels, include every unchanged candidate span and weight positive boundary, casing and sound labels 1, 3 and 5. Sum the three independently normalized losses.
- Use MLX on M2 Pro and M3 Ultra, seed 413, shuffled shards and batches of approximately 6,144 heard words grouped by length. AdamW uses a 3% warmup cap on cosine decay to one tenth of peak, weight decay 0.01 and global gradient clipping at 1. Teacher peak 0.001 (0.00005 for pretrained parameters), student peak 0.00015. Divide peaks by the pass number and retain optimizer state across passes. Adam coefficients are 0.9 and 0.98 for the teacher, 0.9 and 0.999 for the student.

### Matched pilots and selection

Compare the original data and the new selection at exactly 6,144,000 heard words and 1,000 updates on the same GPU. Use identical starting tensors (matching SHA-256), the same per-step schedule and seed. After 990 regular batches, split the remaining word budget across ten contiguous batches of whole examples in the next unused shard. Compute AP by summing precision times the increase in recall at each distinct score. Score each head independently before cross-head suppression and post-processing. Resolve overlapping sound proposals, skip unchanged casing and require a complete Phase 1 match at the aligned position. Missed candidates remain in the denominator. Average the six provider/fix series equally. Each provider has 1,286 dev utterances.

| Pilot AP | Whisper original → new | Parakeet original → new | Mean original → new |
| --- | ---: | ---: | ---: |
| Boundary | 18.16 → 24.49% | 24.18 → 37.46% | 21.17 → 30.97% |
| Casing | 9.76 → 9.16% | 30.26 → 27.60% | 20.01 → 18.38% |
| Sound-alike | 0.39 → 0.65% | 0.06 → 0.08% | 0.22 → 0.37% |

Mean AP rose from 13.80% to 16.57%. The paired 95% bootstrap interval for the change was +0.99 to +4.56 percentage points over 2,000 resamples of 1,286 clips, retaining both providers together. Capitalization hits rose from 41 to 80 out of 455, but lowercasing hits after terminal punctuation fell from 144 to 114 out of 285. These are direct head decisions. Some raw lowercase words become capitals only during post-processing.

### Sound ranking

[Validation](../../../Tools/KeyVoxTextTaggerTraining/validation.py) inserts one complete substitution in each of 2,500 unused clean windows from source document IDs absent from the new training selection. On interior spans, both heard-form word adjacencies occur in the clean selection for 1,143 / 2,010 synthetic and 236 / 400 real substitutions. Both intended adjacencies occur for 1,890 / 2,010 synthetic but only 253 / 400 real substitutions. Adjacent word counts measure local plausibility, not semantic fit.

The heard form was at least as frequent as its target for 852 / 2,500 synthetic and 284 / 446 eligible real errors. Case-folded normalized edit distance was below 0.4 for 596 / 2,500 versus 243 / 446. The table’s first alternative matched 591 / 2,500 versus 172 / 446. The [sound loss](../../../Tools/KeyVoxTextTaggerTraining/sound_weights.py) reweights synthetic positives by iterative proportional fitting to marginal histograms of frequency ratio, edit distance, both frequency bands, initial case agreement, contraction presence and candidate rank. Smooth bins, clip factors to 1/12 through 12, then preserve total positive mass. Apply from teacher pass four and throughout distillation. A fourth pass from the same pass-three checkpoint with unchanged weights gave 1.73% Whisper and 0.59% Parakeet sound AP versus 2.01% and 0.81% with reweighting.

The [head diagnostic](../../../Tools/KeyVoxTextTaggerTraining/sound_ranking.py) counts every candidate span independently before overlap resolution, with recall restricted to eligible errors. Cells compare teacher pass one → selected pass four. Keep margin fell from 3.098 to 2.785. Removing it would promote more targets but also changes the competing proposals. It remains learned.

| Set | Eligible / spans | Intended ranks first among alternatives | Keep wins on error | Exact wins | Exact with no margin | Eligible AP |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Whisper | 252 / 49,522 | 167 → 169 | 203 → 185 | 35 → 52 | 83 → 107 | 4.03 → 4.97% |
| Parakeet | 194 / 49,644 | 138 → 138 | 170 → 160 | 19 → 26 | 61 → 77 | 1.05 → 1.68% |
| Synthetic | 2,500 / 33,376 | 2,145 → 2,164 | 536 → 456 | 1,747 → 1,833 | 2,042 → 2,072 | 53.73 → 56.12% |

### Checkpoint and quantization results

Stop on the first full pass without an increase in mean dev AP. Teacher passes scored 17.983%, 18.332%, 18.489%, 18.864% and 18.812%. Distill pass four. Student passes scored 13.118%, 14.321%, 14.671% and 14.452%. Export pass three at the exact Phase 4 shape. The original-data teacher fell from 12.585% to 11.944%. The original-data student reached 7.575% and 8.591% before regeneration.

[Precision and recall at 15 thresholds](english-dev-curves.csv) include counts of exact matches and proposals. Precision is undefined for zero proposals. The baseline columns use the best completed original-data FP32 checkpoints. These dev curves measure ranking against verified labels before downstream processing. They do not classify unverified proposals as harmful.

| Provider | Fix | Errors / utterances with error | Original teacher AP | New teacher AP | Original student AP | New student AP | W8A32 AP |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Whisper | Boundary | 189 / 162 | 11.256% | 26.232% | 8.480% | 27.684% | 27.357% |
| Whisper | Casing | 553 / 327 | 7.200% | 11.664% | 5.493% | 6.744% | 6.733% |
| Whisper | Sound-alike | 622 / 454 | 0.823% | 2.006% | 0.227% | 0.265% | 0.268% |
| Parakeet | Boundary | 134 / 112 | 26.098% | 40.632% | 15.273% | 32.302% | 32.235% |
| Parakeet | Casing | 426 / 285 | 29.865% | 31.838% | 22.058% | 20.911% | 20.960% |
| Parakeet | Sound-alike | 428 / 329 | 0.269% | 0.812% | 0.017% | 0.119% | 0.119% |
| Macro | All | 2,352 / 2,572 provider transcripts | 12.585% | 18.864% | 8.591% | 14.671% | 14.612% |

The v1 [runtime configuration](../../../Tools/Models/text-tagger/tagger_config.json) pinned all three mapped files. Independent export reproduced the 14,353,548-byte v1 weights byte for byte. Across 1,052,692 output values, the FP32 to W8A32 absolute logit difference averaged 0.013860 and peaked at 0.182308. Probability differences averaged 0.00010143 and peaked at 0.037967. At the selected thresholds two transcripts changed proposed edits after quantization. Swift reproduced every W8A32 decision on dev.

### Dev thresholds and outcomes

Use the recorded raw outputs from 743 random and 543 targeted dev clips per provider. [Replay](../../../Tools/KeyVoxEvalRunner/Sources/TaggerReplay/Replay.swift) tags inline text once and maps the edits to both variants before processing paragraphs. Give every comparison its own analyzer so a fallback on one input cannot change another. All 221 edited transcripts reproduced the captured baseline when processed without edits. Phase 6 lock resolution remains separate.

Require at least four full fixes per harmful edit separately for each fix and provider. Disable sound-alikes. Compare 1,532 distinct nonempty sets of boundary and casing edits across the dev transcripts, including each possible combination induced by the 0.001 grid. Evaluate their combined outputs and leave-one-out ablations in Swift. The English configuration is shared. Require each enabled fix to recover at least one error on both providers. Minimize the sum of the cutoffs, preferring more full fixes on ties. Pending votes contribute zero harms during the search. Require all decisions at the chosen point to have final judgments.

The v1 cutoffs were **remove 0.000, comma 0.955, casing 0.926, sound-alike 1.000**. Confidence must be strictly greater. Removal still has to beat keep and comma outright. At 0.954 for comma, Whisper has 14 harmful boundary edits for 48 fixes. At 0.925 for casing, Parakeet has 20 harmful casing edits for 76 fixes. Both exceed the limit.

A full fix recovers a verified error at its aligned position, including the entire intended sequence for a substitution. Withhold each edit in turn. Identical downstream output counts as unnecessary. For remaining off-reference changes, three independent reviewers compare randomized versions against the reference, using majority votes and fresh blind adjudication on a three-way split. Other helpful edits improve text without directly recovering a verified error of that type.

Of 271 edits, 153 directly repaired labeled errors, 37 were otherwise helpful, 43 were harmful and 38 were unnecessary. Boundary edits also recovered 45 Whisper and 21 Parakeet casing errors, verified against the ablations. This gives 219 complete recoveries of 2,352 errors. These are in-sample dev outcomes. The test split remains reserved.

Cells give events / affected utterances for 1,286 utterances per provider. Leaving the text unchanged retains the errors shown and makes zero fixes or edits. Clean counts edits on utterances without a verified error of that type.

| Provider | Fix | Errors | Full fixes | Harmful | Unnecessary | Other helpful | Clean |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Whisper | Boundary | 189 / 162 | 48 / 43 | 12 / 12 | 0 | 12 / 12 | 7 / 7 |
| Whisper | Casing | 553 / 327 | 55 / 49 | 7 / 7 | 19 / 19 | 5 / 5 | 13 / 13 |
| Whisper | Sound-alike | 622 / 454 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | Boundary | 134 / 112 | 40 / 37 | 5 / 5 | 0 | 5 / 5 | 5 / 5 |
| Parakeet | Casing | 426 / 285 | 76 / 70 | 19 / 19 | 19 / 18 | 15 / 15 | 30 / 29 |
| Parakeet | Sound-alike | 428 / 329 | 0 | 0 | 0 | 0 | 0 |

Each sound error counts once, including absent candidates. Group edits to correct text by heard and replacement length.

| Provider | Heard → intended | Errors | Full fixes | Harmful | Unnecessary | Other helpful | Clean |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Whisper | 1 → 1 | 320 / 251 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 1 → 1 | 223 / 185 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 1 → 2 | 77 / 75 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 1 → 2 | 49 / 48 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 1 → 3 | 3 / 3 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 1 → 3 | 2 / 2 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 2 → 1 | 126 / 111 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 2 → 1 | 111 / 101 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 2 → 2 | 50 / 45 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 2 → 2 | 28 / 28 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 2 → 3 | 11 / 11 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 2 → 3 | 4 / 4 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 2 → 4 | 1 / 1 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 2 → 4 | 0 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 3 → 1 | 7 / 7 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 3 → 1 | 1 / 1 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 3 → 2 | 13 / 13 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 3 → 2 | 7 / 7 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 3 → 3 | 4 / 4 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 3 → 3 | 2 / 2 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 4 → 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 4 → 1 | 1 / 1 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 4 → 2 | 1 / 1 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 4 → 2 | 0 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 4 → 3 | 3 / 3 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 4 → 3 | 0 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 4 → 4 | 4 / 4 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 4 → 4 | 0 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 5 → 2 | 1 / 1 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 5 → 2 | 0 | 0 | 0 | 0 | 0 | 0 |
| Whisper | 6 → 3 | 1 / 1 | 0 | 0 | 0 | 0 | 0 |
| Parakeet | 6 → 3 | 0 | 0 | 0 | 0 | 0 | 0 |

Cased and punctuated distances sum per-utterance Levenshtein edits over 36,733 whitespace-separated words or 215,917 Unicode characters per provider.

| Provider | Unchanged WER | W8A32 WER | Unchanged CER | W8A32 CER |
| --- | ---: | ---: | ---: | ---: |
| Whisper | 5,500 (14.9729%) | 5,441 (14.8123%) | 14,265 (6.6067%) | 14,099 (6.5298%) |
| Parakeet | 4,614 (12.5609%) | 4,532 (12.3377%) | 10,830 (5.0158%) | 10,669 (4.9413%) |

### Trained W8A32 verification

Same Phase 4 release procedure on the v1 weights, 19,996,140 mapped bytes and 4,022 forward values. These maxima compare the runtime to the **quantized** PyTorch reference. The physical AU ran the same parity probe after timing in a separate process from the benchmark host.

| Platform | Median ms | p95 ms | Heap MB | Footprint delta MB | GEMM | Logits | Probability |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| M2 Pro | 6.65 | 11.30 | 6.61 | 5.96 | 3.81e-6 | 9.42e-6 | 5.36e-7 |
| iPhone 18 Pro Simulator | 15.92 | 26.13 | 6.35 | 3.23 | 3.81e-6 | 9.66e-6 | 6.56e-7 |
| iPhone 13 Pro AU | 9.34 | 10.01 | 4.26 | 2.18 | 3.81e-6 | 9.42e-6 | 5.36e-7 |

## English model v2

v2 is the current English model. It replaces the v1 weights and thresholds in the [runtime configuration](../../../Tools/Models/text-tagger/tagger_config.json). The tokenizer, table, runtime shape and 19,996,140 mapped bytes are unchanged. Unlike v1, real engine transcripts of speaker-disjoint training speech supply gradient updates. Selection and calibration use the same 1,286 dev clips per provider and 2,352 verified errors. The 215 test clips remain unscored.

### Fast dev loop

[dev_inputs.py](../../../Tools/KeyVoxTextTaggerTraining/dev_inputs.py) packs the frozen dev captures like a shard (`dev-packed.npz`, `.pkl` and cached teacher states in `.npy`). It stores a verdict for every possible non-keep edit. An edit that recovers a verified error at its aligned position is full, as in replay. Otherwise an oracle compares the edit with the aligned reference:

- Casing is helpful when it produces the reference word and harmful when the heard word already matches it. Unaligned words are neutral.
- Boundary is harmful where the reference ends a sentence and helpful where it has no mark or a comma. Unaligned gaps are neutral.
- Sound-alike compares word-level Levenshtein distance to the case-folded reference. Closer is helpful, farther harmful, equal neutral.

[fast_dev.py](../../../Tools/KeyVoxTextTaggerTraining/fast_dev.py) scores teacher or student checkpoints in one batched pass. It mirrors `tune.proposals` and the curves' span resolution. A lowercase edit at the start of the text or after terminal punctuation counts as unnecessary, even when it matches a verified error, because sentence capitalization restores the capital unless a boundary edit joins the words. It reports AP per provider and fix and a bar: the largest full-fix total at one shared strict cutoff where each provider has full > 0 and full ≥ 4 × (harmful + 0.5 × neutral). Neutral counts half because about 11 of the 29 oracle-neutral edits in the 271-edit v1 panel audit were harmful.

[proxy.py](../../../Tools/KeyVoxTextTaggerTraining/proxy.py) trains teacher or student runs with the full-scale objective, schedule and seed on a seeded selection of shards, ten by default. Extra shard entries can name their own directory, soft-target directory and repeat count. The v2 runs used all 101 shards.

| Checkpoint | Full-scale AP | Fast dev AP |
| --- | ---: | ---: |
| Teacher pass 1 | 17.983% | 17.98% |
| Teacher pass 2 | 18.332% | 18.41% |
| Teacher pass 3 | 18.489% | 18.49% |
| Teacher pass 4 | 18.864% | 18.90% |
| Teacher pass 5 | 18.812% | 18.82% |
| Student pass 1 | 13.118% | 13.12% |
| Student pass 3 (v1) | 14.671% | 14.67% |
| Student pass 4 | 14.452% | 14.45% |
| Original-data pilot | 13.80% | 13.80% |
| New-data pilot | 16.57% | 16.58% |

Both select teacher pass four. Ten-shard proxy runs preserve the full-scale rankings.

| Comparison | Ten-shard proxy | Full scale |
| --- | ---: | ---: |
| Teacher mean AP, original → new data | 12.18 → 15.59% | 12.585 → 18.864% |
| Sound AP W / P, unweighted → weighted | 1.77 / 0.69 → 1.89 / 0.88% | 1.73 / 0.59 → 2.01 / 0.81% |

On an M3 Ultra a teacher pass took about 7 minutes plus about 1 minute of dev evaluation, and a student pass about 22 minutes. A ten-shard teacher proxy trains in 35–40 seconds on the M3 Ultra and about 135 seconds on an M2 Pro. Scoring takes 0.2–1.5 seconds.

The agreement table uses the original verdicts. Later measurements count a lowercase edit at a sentence start or terminal slot as unnecessary, because sentence capitalization restores the word unless a boundary edit also joins it, and judge sound-alikes by word distance to the reference. Under these verdicts the v1 teacher scores 15.42% and the v1 student 11.90%.

### Real engine transcripts

[engine_audio.py](../../../Tools/KeyVoxTextTaggerTraining/engine_audio.py) extracts gold-flagged VoxPopuli English **training** segments of 4–30 seconds at 16 kHz mono. It skips unknown speakers and every `ep:` speaker in the [candidate manifest](../../datasets/text-tagger/clips.csv), so no dev or test speaker enters. Shards 3–29 at the pinned revision `42f01879c780b4a2e90ec0b4f616c2ece526e4f1` (CC0 dataset files) supplied 15,238 clips, about 46 hours. The source pins list digests for shards 0–2 only. The [Mac CLI](../../../Tools/KeyVoxEvalRunner/README.md) transcribed every clip with the shipping Whisper Base and Parakeet models.

[real_rows.py](../../../Tools/KeyVoxTextTaggerTraining/real_rows.py) aligns each transcript to its reference. Apart from sound-alike positives, words inside recognition errors stay unlabeled.

- A substitution is a sound-alike positive only when the table offers the reference span for the heard span. Spacing, hyphenation, dialect spelling and contraction-versus-expansion differences do not count. Apostrophes still count, so its and it's or citizens and citizens' differ. A dialect class applies only after a stem of at least three letters, so four and for or filled and filed differ. A contraction matches its expansion when the part before the apostrophe is the first word, or the first word plus the second word's initial, and the clitic ends the second word. Spelling alone cannot separate can't from can it, so that pair still counts as a contraction. Keep the positive only when the other engine heard that stretch as the reference has it.
- Casing labels take the reference case of aligned words, except at reference sentence starts and the first word.
- Boundary labels follow reference punctuation after a heard terminal mark. `--no-boundary` omits them.
- Correctly heard table spans become `keep_original` examples. Duplicate texts are dropped.

The output has 27,483 rows, 778,645 heard words and 2,381 confirmed sound-alike positives. v2 trained on an earlier labeling with 2,240, which also discarded apostrophe-only differences and dialect classes without a stem. The fix changes only sound-alike labels, and sound-alikes stay disabled. Reference punctuation follows the transcribers' house style. Training the teacher on those boundary labels cut the dev boundary bar from 67 to 26, so v2 omits them.

### Recipe

- **Teacher:** fine-tune the v1 teacher for one pass over all 101 shards plus the real rows without boundary labels, repeated 30 times, peak 0.0002. Fast dev AP 15.92 versus 15.42 for the v1 teacher, casing bar 139 versus 28, boundary bar 67 unchanged. Regenerate soft targets from it.
- **Student:** fine-tune the v1 student for one pass over all 101 shards plus the same real rows repeated 20 times, distilled from the new teacher's targets, peak 0.00003. Fast dev AP 14.53 versus 11.90 for the v1 student.
- **Rejected:** real boundary labels (teacher boundary bar 26), and a student distilled from the v1 teacher with real rows including boundary labels (student casing bar 0).

### Thresholds and outcomes

Calibration repeats the v1 search and Swift replay. Three independent text reviewers judged each unresolved edit blind over three rounds of 853, 63 and 7 items. All three agreed on 811 of the first 853. The cutoffs are **remove 0.000, comma 0.934, casing 0.955, sound-alike 1.000**. Sound-alikes stay disabled. The weights SHA-256 is `a1b4b05061f356e1f265bf84adf64c398b168f4115f620e75328ada572ce8bb3` (14,353,548 bytes).

The final Swift replay passes the four-to-one harm rule for every provider and fix. Recall divides full fixes by errors.

| Provider | Fix | Errors | Full fixes | Harmful | Unnecessary | Other helpful | Recall | v1 full / harmful |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Whisper | Boundary | 189 | 55 | 13 | 1 | 14 | 29.1% | 48 / 12 |
| Whisper | Casing | 553 | 134 | 12 | 90 | 6 | 24.2% | 55 / 7 |
| Whisper | Sound-alike | 622 | 0 | 0 | 0 | 0 | 0.0% | 0 / 0 |
| Parakeet | Boundary | 134 | 43 | 9 | 0 | 5 | 32.1% | 40 / 5 |
| Parakeet | Casing | 426 | 81 | 20 | 80 | 14 | 19.0% | 76 / 19 |
| Parakeet | Sound-alike | 428 | 0 | 0 | 0 | 0 | 0.0% | 0 / 0 |

Distances use the v1 definitions.

| Provider | Unchanged WER | v2 WER | Unchanged CER | v2 CER |
| --- | ---: | ---: | ---: | ---: |
| Whisper | 5,500 (14.9729%) | 5,375 (14.6326%) | 14,265 (6.6067%) | 14,014 (6.4905%) |
| Parakeet | 4,614 (12.5609%) | 4,534 (12.3431%) | 10,830 (5.0158%) | 10,664 (4.9389%) |

The iPhone 13 Pro AU repeated the Phase 4 procedure with v2 and passed.

| Platform | Median ms | p95 ms | Heap MB | Footprint delta MB | GEMM | Logits | Probability |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| iPhone 13 Pro AU | 9.25 | 10.28 | 4.57 | 1.88 | 3.34e-6 | 1.08e-5 | 9.5e-7 |

### Sound-alike research

Sound-alikes stay disabled. All results use fast dev scoring. The top 40 are the 40 most confident sound edits.

| Checkpoint | Sound AP W / P | Top 40 full / harmful |
| --- | ---: | ---: |
| v1 teacher | 1.99 / 0.84% | 10 / 20 |
| v2 teacher | 1.47 / 0.57% | 9 / 19 |
| v1 student | 0.27 / 0.12% | 4 / 31 |
| v2 student | 0.16 / 0.10% | 3 / 30 |

No checkpoint reaches the bar except one teacher variant with four full fixes. These interventions also missed it:

- Real engine rows, from about 6,000 to all 27,483.
- Pruning the table with real confusion counts, or adding real confusion likelihood as a feature.
- Gating on engine per-word confidence (Whisper token probability, Parakeet token probability).
- Relabeling synthetic positives that a causal language model cannot support from context, at 5, 10 and 15 nats. Student sound AP 0.08–0.18%.
- Distilling combined teacher and language-model scores on 302,493 spans from 16 shards including all real rows. The student stopped proposing (0.00 / 0.00%).

A 1.5B causal language model prefers the intended text by a median of 15 nats on synthetic corruptions but only 4 nats on real engine errors.

Judges rescored the 6,000 most plausible dev spans, prefiltered by teacher and masked language model scores. Combination weights were tuned on dev, so these are upper bounds, not calibrated results.

| Judge | Full at bar | Whisper full / harmful / neutral | Parakeet full / harmful / neutral |
| --- | ---: | ---: | ---: |
| mmBERT-small masked substitution, zero-shot (AP 2.49 / 1.24%) | 0 | — | — |
| Qwen2.5-1.5B (Apache-2.0) sentence likelihood | 26 | 17 / 0 / 2 | 9 / 2 / 0 |
| Qwen2.5-1.5B + 0.5 × teacher logit | 41 | 29 / 0 / 4 | 12 / 2 / 2 |
| Qwen2.5-0.5B + 0.5 × teacher logit | 38 | 28 / 1 / 6 | 10 / 1 / 2 |

Fresh students with the same 20-shard and real-row budget also failed: 324 wide and six layers (10,900,945 parameters) gave sound AP 0.03 / 0.05%, 648 wide and six layers (33,229,729) 0.01 / 0.23%, 648 wide and twelve layers (62,910,721) 0.04 / 0.10%. All three have bar 0, so student size is not the limit within this range.

The smallest passing judge ran in MLX bf16 on an M2 Pro, one batch per utterance over its roughly 17 candidate sentences, on 300 dev utterances. It cannot run inside the fixed runtime shape.

| Measure | Qwen2.5-0.5B judge | Trained tagger, M2 Pro |
| --- | ---: | ---: |
| Parameters | 494,032,768 | 10,900,945 |
| Bytes | 988,097,824 weights (≈494 MB at 8 bits) | 19,996,140 mapped |
| Median ms | 389.4 | 6.65 |
| p95 ms | 1,375.7 | 11.30 |
| Peak memory MB | 4,181 | 6.61 heap |

## Frozen membership

Random dev IDs

```text
f01 f1017 f1019 f1034 f1051 f1103 f1121 f1146 f1155 f1156 f1159 f1162 f1181 f1183 f1217 f1227 f1240 f1255
f1270 f1279 f1283 f1291 f1314 f1322 f1340 f1342 f1352 f1357 f1363 f1366 f1393 f1394 f1420 f1430 f1440
f1444 f1491 f1494 f1497 f15 f1507 f1510 f1526 f1537 f1544 f1559 f1567 f1568 f1581 f1589 f1615 f1623 f1630
f1656 f1672 f1674 f1685 f1693 f1708 f1709 f1727 f1740 f1744 f1763 f1795 f1796 f1827 f1836 f1855 f1875
f1909 f1919 f1927 f1928 f1941 f1943 f1952 f1953 f1964 f1980 f1991 f1995 f2017 f2054 f2071 f2079 f2080
f2081 f2084 f2119 f2136 f2148 f2150 f2157 f2192 f2196 f2207 f2208 f2223 f2228 f2242 f2266 f2273 f2277
f2280 f2305 f2344 f2345 f2379 f2380 f2385 f2393 f2410 f2415 f2444 f2451 f2478 f2485 f2497 f2506 f2514
f2526 f2553 f2566 f2570 f2579 f2627 f2628 f2635 f2652 f2683 f2701 f2702 f2720 f2722 f2725 f2739 f2757
f2765 f2768 f2769 f2776 f2777 f2780 f2781 f2797 f2820 f2822 f2824 f2825 f2840 f2845 f2900 f2908 f2937
f2940 f2946 f2951 f2967 f2973 f2987 f2996 f3022 f3023 f3027 f3033 f3069 f3079 f3097 f3109 f3124 f3125
f3126 f3127 f3142 f3183 f3205 f3213 f3219 f3252 f3267 f3315 f3324 f3326 f3349 f3355 f3357 f3382 f3407
f3417 f3453 f3458 f3491 f3495 f3528 f3537 f3568 f3584 f3588 f3629 f3634 f3661 f3668 f3685 f3700 f3702
f3703 f3714 f3753 f3763 f3770 f3783 f3800 f3804 f3813 f3826 f3829 f3833 f3843 f3845 f3857 f3871 f3914
f3920 f3947 f3949 f3951 f3957 f3986 f4008 f4021 f4034 f4042 f4044 f4047 f4083 f4099 f4136 f4146 f4156
f4172 f4193 f4199 f4212 f4218 f4225 f4277 f4296 f4299 f4304 f4313 f4317 f4328 f4329 f4331 f4343 f4347
f4378 f4440 f4464 f4468 f4474 f4492 f4514 f4517 f4532 f4537 f4570 f4576 f4580 f4585 f4586 vp0_1027
vp0_1046 vp0_1056 vp0_1159 vp0_1203 vp0_133 vp0_1341 vp0_1397 vp0_144 vp0_1631 vp0_1685 vp0_1691 vp0_1711
vp0_1729 vp0_1809 vp0_182 vp0_1864 vp0_1869 vp0_1956 vp0_1986 vp0_2024 vp0_2108 vp0_2160 vp0_222 vp0_2229
vp0_2248 vp0_2274 vp0_2298 vp0_2319 vp0_2382 vp0_242 vp0_2543 vp0_2575 vp0_2613 vp0_2707 vp0_2760
vp0_2780 vp0_2802 vp0_2837 vp0_2852 vp0_2854 vp0_2865 vp0_2990 vp0_3001 vp0_3052 vp0_3105 vp0_3161
vp0_3171 vp0_3181 vp0_3190 vp0_3241 vp0_3253 vp0_3337 vp0_3379 vp0_3411 vp0_3432 vp0_3455 vp0_3484
vp0_3551 vp0_3616 vp0_3642 vp0_3716 vp0_3840 vp0_3905 vp0_4021 vp0_4025 vp0_4065 vp0_4095 vp0_4096
vp0_4106 vp0_4114 vp0_4182 vp0_4196 vp0_427 vp0_4402 vp0_4448 vp0_4471 vp0_4521 vp0_4581 vp0_4617
vp0_4669 vp0_4728 vp0_4816 vp0_4837 vp0_4887 vp0_4888 vp0_4949 vp0_4989 vp0_5029 vp0_5048 vp0_5058
vp0_5091 vp0_5094 vp0_5108 vp0_5208 vp0_5233 vp0_526 vp0_5336 vp0_535 vp0_54 vp0_551 vp0_5522 vp0_5541
vp0_5720 vp0_5795 vp0_5859 vp0_595 vp0_5955 vp0_5970 vp0_6040 vp0_6041 vp0_608 vp0_652 vp0_685 vp0_697
vp0_776 vp0_837 vp0_846 vp0_873 vp0_883 vp0_928 vp0_939 vp0_966 vp1_1094 vp1_1106 vp1_125 vp1_1268
vp1_1308 vp1_1425 vp1_1510 vp1_160 vp1_1614 vp1_1785 vp1_1836 vp1_187 vp1_1874 vp1_1930 vp1_1957 vp1_2017
vp1_2032 vp1_2291 vp1_2301 vp1_2369 vp1_2371 vp1_2382 vp1_239 vp1_2452 vp1_2477 vp1_2501 vp1_2502
vp1_2514 vp1_2519 vp1_2595 vp1_2645 vp1_274 vp1_2767 vp1_2783 vp1_2811 vp1_2885 vp1_2962 vp1_3011
vp1_3110 vp1_3145 vp1_3152 vp1_3177 vp1_3210 vp1_3215 vp1_3233 vp1_3244 vp1_3275 vp1_3332 vp1_3393
vp1_3445 vp1_3456 vp1_3474 vp1_3475 vp1_348 vp1_3505 vp1_3544 vp1_3618 vp1_3659 vp1_3750 vp1_378 vp1_381
vp1_3848 vp1_39 vp1_391 vp1_3925 vp1_397 vp1_4030 vp1_4039 vp1_4175 vp1_4187 vp1_4266 vp1_4269 vp1_4313
vp1_436 vp1_4410 vp1_447 vp1_4497 vp1_4520 vp1_4528 vp1_4761 vp1_4765 vp1_4820 vp1_484 vp1_4908 vp1_4919
vp1_4933 vp1_5036 vp1_5103 vp1_5258 vp1_5361 vp1_5412 vp1_5432 vp1_546 vp1_5466 vp1_5481 vp1_5590
vp1_5610 vp1_5652 vp1_5656 vp1_5689 vp1_58 vp1_5804 vp1_5947 vp1_5976 vp1_598 vp1_6005 vp1_6059 vp1_6074
vp1_629 vp1_706 vp1_801 vp1_813 vp1_88 vp1_903 vp1_917 vp1_931 vp2_1059 vp2_1078 vp2_1084 vp2_1086
vp2_1102 vp2_1316 vp2_1477 vp2_1485 vp2_153 vp2_1626 vp2_1636 vp2_168 vp2_1789 vp2_1818 vp2_1830 vp2_1840
vp2_1947 vp2_1953 vp2_2025 vp2_2059 vp2_2114 vp2_2160 vp2_2204 vp2_2242 vp2_2374 vp2_2419 vp2_2481
vp2_2527 vp2_2547 vp2_2596 vp2_2626 vp2_2627 vp2_2639 vp2_2660 vp2_2689 vp2_2703 vp2_2790 vp2_2809
vp2_2810 vp2_2849 vp2_287 vp2_2908 vp2_298 vp2_2996 vp2_3048 vp2_3113 vp2_3146 vp2_3148 vp2_3210 vp2_3235
vp2_3237 vp2_3283 vp2_3370 vp2_3426 vp2_3451 vp2_3535 vp2_3546 vp2_3573 vp2_360 vp2_3624 vp2_366 vp2_368
vp2_373 vp2_3861 vp2_3862 vp2_3971 vp2_4009 vp2_4120 vp2_4217 vp2_4357 vp2_4387 vp2_4402 vp2_4444
vp2_4453 vp2_4505 vp2_4542 vp2_4712 vp2_4717 vp2_4766 vp2_4815 vp2_4890 vp2_498 vp2_5 vp2_5006 vp2_503
vp2_5050 vp2_5112 vp2_5139 vp2_5147 vp2_5162 vp2_5251 vp2_5296 vp2_5376 vp2_559 vp2_5656 vp2_5666
vp2_5699 vp2_5726 vp2_58 vp2_5836 vp2_5886 vp2_5910 vp2_5918 vp2_5922 vp2_6049 vp2_6068 vp2_6077 vp2_643
vp2_644 vp2_874 vp2_904 vp2_95 vp2_997 yj0008 yj0012 yj0044 yj0045 yj0046 yj0048 yj0052 yj0055 yj0059
yj0061 yj0063 yj0066 yj0069 yj0071 yj0073 yj0074 yj0075 yj0078 yj0079 yj0080 yj0082 yj0083 yj0087 yj0113
yj0115 yj0118 yj0119 yj0125 yj0126 yj0127 yj0130 yj0131 yj0139 yj0144 yj0148 yj0151 yj0158 yj0160 yj0164
yj0166 yj0168 yj0170 yj0172 yr0001 yr0003 yr0004 yr0055 yr0056 yr0058 yr0059 yr0078 yr0089 yr0091 yr0094
yr0100 yr0127 yr0134 yr0166 yr0167 yr0168 yr0169 yr0170 yr0171 yr0172 yr0177 yr0179 yr0180 yr0181 yr0186
yr0189 yr0190 yr0192 yr0193 yr0194 yr0195 yr0201 yr0203 yr0204 yr0210 yr0212 yr0213 yr0214 yr0215 yr0216
yr0217 yr0218 yr0221 yr0224 yr0225 yr0226 yr0227 yr0228 yr0229 yr0235 yr0236 yr0237 yr0239 yr0241 yr0249
yr0258 yr0266 yr0267 yr0273 yr0276 yr0296 yr0301 yr0357 yr0386 yr0389 yr0391 yr0395 yr0396 yr0409 yr0412
yr0417 yr0420 yr0424 yr0427 yr0430
```

Targeted dev IDs

```text
f02 f03 f05 f06 f07 f08 f09 f10 f1002 f1024 f1025 f1036 f1039 f1060 f1064 f1076 f1085 f1090 f1091 f1113
f1118 f1123 f1133 f1137 f1144 f1148 f1150 f1153 f1154 f1169 f1173 f1174 f1178 f1193 f1196 f12 f1204 f1206
f1208 f1209 f1215 f1229 f1231 f1249 f1252 f1253 f1261 f1264 f1275 f1277 f1278 f1281 f1288 f1289 f1300
f1306 f1329 f1335 f1338 f1350 f1354 f1377 f1380 f1385 f1388 f14 f1458 f1462 f1468 f1483 f1498 f1501 f1512
f1522 f1523 f1531 f1536 f1540 f1555 f1565 f1570 f1587 f1595 f1614 f1634 f1643 f1649 f1673 f1677 f1682
f1684 f1688 f1696 f1701 f1704 f1714 f1715 f1719 f1720 f1734 f1756 f1762 f1784 f1787 f1800 f1808 f1813
f1834 f1835 f1845 f1856 f1859 f1885 f1888 f1934 f1949 f1962 f2008 f2036 f2047 f2055 f2062 f2073 f2077
f2078 f2086 f2088 f2097 f2103 f2109 f2124 f2126 f2133 f2139 f2144 f2146 f2160 f2166 f2177 f2193 f2197
f2215 f2220 f2225 f2234 f2252 f2264 f2268 f2285 f2316 f2320 f2332 f2357 f2364 f2377 f2411 f2426 f2448
f2459 f2473 f2476 f2482 f2487 f2519 f2525 f2549 f2572 f2589 f2590 f2609 f2621 f2678 f2682 f2693 f2706
f2714 f2723 f2734 f2764 f2810 f2814 f2831 f2876 f2895 f2911 f2923 f2954 f2969 f2997 f2999 f3013 f3020
f3026 f3050 f3085 f3101 f3102 f3113 f3116 f3118 f3119 f3139 f3149 f3151 f3158 f3165 f3173 f3210 f3285
f3289 f3299 f3343 f3345 f3348 f3372 f3373 f3380 f3430 f3432 f3441 f3464 f3476 f3478 f3488 f3494 f3520
f3527 f3555 f3563 f3566 f3582 f3583 f3621 f3681 f3682 f3738 f3743 f3774 f3781 f3788 f3796 f3803 f3811
f3814 f3851 f3864 f3866 f3870 f3885 f3900 f3916 f3923 f3934 f3965 f3975 f3976 f3977 f3982 f3983 f4019
f4023 f4036 f4037 f4059 f4068 f4071 f4072 f4073 f4076 f4082 f4103 f4104 f4116 f4131 f4141 f4153 f4163
f4164 f4175 f4184 f4186 f4189 f4200 f4204 f4209 f4210 f4211 f4216 f4220 f4221 f4228 f4231 f4236 f4245
f4249 f4267 f4270 f4271 f4289 f4290 f4297 f4298 f4300 f4301 f4309 f4311 f4316 f4318 f4322 f4333 f4340
f4353 f4361 f4362 f4364 f4369 f4376 f4382 f4385 f4386 f4393 f4400 f4404 f4407 f4414 f4416 f4433 f4438
f4446 f4448 f4452 f4453 f4465 f4481 f4483 f4488 f4490 f4491 f4493 f4496 f4497 f4499 f4502 f4508 f4511
f4512 f4519 f4526 f4531 f4536 f4550 f4552 f4557 f4575 f4583 v00 v03 v04 v07 v1028 v1033 v1043 v1046 v1063
v1098 v1134 v1145 v1151 v1153 v1165 v1203 v1204 v1213 v1228 v1239 v1317 v1363 v1381 v1412 v1420 v1448
v1475 v1492 v1507 v1531 v1549 v1557 v1565 v1625 v1678 v1707 v1712 v1732 v1766 v1768 v1786 v1878 v1913
v1918 v1924 v1930 v1959 v1972 v1978 v2002 v2017 v21 v22 v24 v25 v30 v31 v40 v43 v45 v52 v54 v60 v69
vp0_1093 vp0_1117 vp0_1120 vp0_1145 vp0_1197 vp0_1250 vp0_1260 vp0_1297 vp0_1390 vp0_1425 vp0_1431
vp0_1481 vp0_1586 vp0_1650 vp0_1671 vp0_1806 vp0_1841 vp0_1849 vp0_1894 vp0_1925 vp0_1972 vp0_1975
vp0_2098 vp0_2157 vp0_218 vp0_2312 vp0_233 vp0_2401 vp0_2523 vp0_2537 vp0_2563 vp0_258 vp0_2620 vp0_2644
vp0_2689 vp0_2824 vp0_286 vp0_2877 vp0_2892 vp0_3070 vp0_3081 vp0_3143 vp0_3316 vp0_3318 vp0_34 vp0_3709
vp0_3754 vp0_3774 vp0_3844 vp0_3955 vp0_399 vp0_4111 vp0_414 vp0_438 vp0_4610 vp0_4724 vp0_4727 vp0_4732
vp0_4764 vp0_4765 vp0_5037 vp0_5065 vp0_5125 vp0_515 vp0_5173 vp0_5194 vp0_5251 vp0_5309 vp0_5354
vp0_5549 vp0_566 vp0_5660 vp0_5670 vp0_5723 vp0_5925 vp0_5999 vp0_6 vp0_6057 vp0_665 vp0_670 vp0_699
vp0_745 vp0_783 vp1_1199 vp1_1228 vp1_1352 vp1_1808 vp1_2106 vp1_217 vp1_2428 vp1_2436 vp1_256 vp1_2823
vp1_2853 vp1_289 vp1_3034 vp1_3048 vp1_3638 vp1_409 vp1_4390 vp1_457 vp1_4849 vp1_5328 vp1_726 vp1_912
vp2_159 vp2_195 vp2_223 vp2_308 vp2_333 vp2_633 vp2_738 vp2_824 vp2_825 vp2_984 y300 y302 y401 y403 y406
y408 y411 yq yz2
```

Test IDs

```text
v02 v1000 v1006 v1007 v1009 v1011 v1012 v1013 v1015 v1020 v1025 v1032 v1034 v1036 v1037 v1038 v1042 v1051
v1056 v1058 v1059 v1060 v1061 v1065 v1070 v1071 v1073 v1083 v1088 v1090 v1091 v1101 v1108 v1121 v1126
v1133 v1139 v1147 v1157 v1158 v1162 v1170 v1178 v1186 v1190 v1191 v1194 v1216 v1217 v1218 v1225 v1230
v1236 v1246 v1249 v1263 v1273 v1275 v1278 v1281 v1285 v1291 v1299 v1311 v1333 v1334 v1337 v1347 v1349
v1364 v1378 v1387 v1389 v1399 v14 v1406 v1411 v1417 v1418 v1424 v1427 v1428 v1431 v1450 v1457 v1459 v1462
v1464 v1467 v1470 v1473 v1474 v1484 v1496 v1510 v1511 v1525 v1528 v1540 v1548 v1556 v1566 v1568 v1574
v1576 v1585 v1597 v1599 v1610 v1611 v1621 v1627 v1632 v1637 v1649 v1655 v1661 v1669 v1673 v1674 v1676
v1681 v1684 v1686 v1687 v1691 v1696 v1700 v1701 v1704 v1714 v1721 v1725 v1736 v1746 v1758 v1762 v1767
v1770 v1771 v1776 v1778 v1788 v1799 v1816 v1824 v1837 v1838 v1844 v1850 v1861 v1864 v1865 v1871 v1874
v1877 v1881 v1884 v1885 v1890 v1906 v1922 v1931 v1937 v1939 v1948 v1964 v1973 v1974 v1977 v1985 v1986
v1998 v2000 v2003 v2004 v2005 v2014 v2016 v2021 v2023 v2026 v2028 v2030 v2034 v2036 v2041 v2043 v2048
v2054 v2067 v2076 v2078 v2081 v2084 v2085 v2087 v2089 v2102 v2104 v2107 v2108 v2110 v2112 v29 v32 v35 v41
v44 v47 v50 v53 y201 y502 yz4
```
