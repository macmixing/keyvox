# English dictation baseline

Phase 1 measures today's Mac output on 31 English dev recordings. The 11 test recordings have audio-checked references and provider captures for reference verification only. No test errors or scores enter this baseline.

## Sources and rights

[Source pins](../../datasets/text-tagger/sources.json) identify immutable revisions and SHA-256 digests. The [candidate manifest](../../datasets/text-tagger/clips.csv) identifies the source member, local split, speaker key, YODAS2 interval in seconds and SHA-256 of each panel WAV. IDs refer to recordings, not transcript text. No audio, references, panel votes, model weights or individual provider outputs ship with this repository.

- [ESPnet YODAS2](https://huggingface.co/datasets/espnet/yodas2/blob/1b8ee741784192802c676d3a168eb5f6bbda5059/README.md), Li et al. The card distinguishes [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) original recordings from the [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) dataset. English `en000` audio only. Trimmed to continuous passages, without captions. Spoken introductions identify the presenter of the SVG annotation demo (Loredana), the hosts of Heal Talk Tuesdays and Organic Health Revelations, John of Marketing by John, and Parker of Animoplex. The keys group appearances by speaker and video, including intervals whose introduction falls outside the excerpt.
- [VoxPopuli](https://huggingface.co/datasets/facebook/voxpopuli/blob/42f01879c780b4a2e90ec0b4f616c2ece526e4f1/README.md), Wang et al. [Dataset files](https://github.com/facebookresearch/voxpopuli#license) are CC0 1.0. No upstream code or pretrained models used. © European Union – Source: European Parliament. The [Legal Notice](https://www.europarl.europa.eu/legal-notice/en) permits commercial reuse with attribution and requires a source link for excerpts. Each segment comes from the [English validation file](https://huggingface.co/datasets/facebook/voxpopuli/blob/42f01879c780b4a2e90ec0b4f616c2ece526e4f1/en/validation-00000-of-00001.parquet). The manifest retains the plenary session, date, speech time and speaker ID. Use the complete supplied segments.
- [Google FLEURS](https://huggingface.co/datasets/google/fleurs/blob/70bb2e84b976b7e960aa89f1c648e09c59f894dd/README.md), Conneau et al., CC BY 4.0. The English US metadata publishes no speaker IDs. **Every FLEURS clip is dev-only**, regardless of upstream partition. Count clips and hours only. Cross-corpus identity for these anonymous readers cannot be established.

## Cohorts

| Source | Dev clips | Dev speakers | Dev hours | Test clips | Test speakers | Test hours |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| YODAS2 | 2 | 2 | 0.018472 | 1 | 1 | 0.008694 |
| VoxPopuli | 17 | 17 | 0.062247 | 10 | 10 | 0.039955 |
| FLEURS | 12 | unpublished | 0.032717 | 0 | unpublished | 0 |
| Total | 31 | 19 identified | 0.113436 | 11 | 11 | 0.048649 |

Hours use decoded frame counts before VAD. No identified speaker, source recording or WAV digest crosses splits. The accepted IDs freeze membership independently of future model votes.

- Dev includes `v00 v03 v04 v07 v21 v22 v24 v25 v30 v31 v40 v43 v45 v52 v54 v60 v69`, `f01 f02 f03 f05 f06 f07 f08 f09 f10 f12 f14 f15` and `yq yz2`.
- Test includes `v02 v14 v29 v32 v35 v41 v44 v47 v50 v53 yz4`.

The evaluation design leaves sample size and minimum support per direction open. This sample prioritizes speaker diversity. Events are sparse. Zero observations do not establish a population rate.

### Selection and exclusions

- Screened 362 YODAS2 introductions for speaker evidence and selected 37 possible 20–60 second intervals. Of these, 21 failed continuity (music, edits or additional voices) and nine lacked resolved speech or segmentation in preliminary listening. Seven entered the manifest. The second listener identified jump cuts in one dev interval. One dev and two test intervals had conflicting transcriptions.
- Of 1,753 VoxPopuli English validation rows, 224 lacked a usable speaker ID. From the remaining 70 speakers select one gold segment each, 7–22 seconds, preferring multiple periods then duration closest to 13 seconds. Sort by SHA-256 of the speaker ID and reserve every third speaker for test. Of 47 dev and 23 test candidates, 20/9 had unresolved audio, 9/4 had different word sequences, and 1/0 failed text consensus.
- Select the first 16 distinct FLEURS prompt IDs in upstream dev order with a 7–15 second reading. Three had unresolved audio and one had conflicting words. Other source rows outside the samples were not panel exclusions.

### Reference gate

GPT-6.3 Astra and Gemini 4 Neon listened separately, checking words and segmentation in context. They transcribed YODAS2 from scratch and checked supplied candidates for the other sources. Exclude uncertainty from either listener and require matching case-folded word sequences after apostrophe normalization. Use Astra's rendering for the text ballot. Both listeners and Claude independently compare that rendering with both raw transcripts. Accept only three affirmative votes, allowing minor style variation outside the target fixes. A text vote cannot override an unresolved recording.

## Measurement

The [Mac CLI](../../../Tools/KeyVoxEvalRunner/README.md) decodes the same WAV for both shipping services. Whisper Base loaded its Core ML encoder. Parakeet used the catalog's Core ML v3 EncoderInt4, decoder, preprocessor and JointDecisionv3. The runner preserves paragraphs, inline output, raw UTF-16 seam offsets and detected language. It processes paragraph output with the Mac health-routed analyzer, automatic language, no personal dictionary or hints, multiline lists and no Caps Lock. Whisper returned English on 24 dev clips and another language on seven. Parakeet supplied no language on all 31. All dev clips remain in the denominator.

Unchanged words and boundaries are keep decisions. The unchanged sound-alike span is the original sequence. Neither contributes an error. The unit is one verified error in today's processed text. Match Unicode letters and digits with internal apostrophes, ignoring case for alignment. Minimize word edits, preferring more exact matches on ties. The three panelists independently judge the resulting candidates in context. Count only unanimous positives. This conservative count omits disputed labels and errors without a usable alignment.

- **Boundary** counts a false sentence ending. Map back to the original paragraph text. A double newline denotes a seam. Otherwise it is in-chunk. The intended gap determines `remove` or `replace_with_comma`. When the following word differs, use the neighboring matches to locate the reference span and require unanimous agreement on the repair. Skip ellipses and genuine endings.
- **Casing** counts an aligned word with incorrect case. Record its intended action as `lowercase`, `capitalized` or `all_caps`. A false split and wrong case can co-occur. Exclude mixed-case targets and words after ellipses.
- **Sound-alike** counts a whole substituted sequence with the same or nearly the same pronunciation. Store both word arrays, zero-based start indices and exact lengths. Empty sides, numeric rendering, spelling styles and unrelated recognition errors do not count. Each unequal-length phrase counts once. Directions run from heard to intended.

## English dev results

Both providers ran on the same 31 clips. Of 96 candidate events, 32 received three positive votes, 13 split the panel and 51 received none. The 32 verified errors occurred on 11 distinct clips. A clip can contribute to more than one row.

Each ballot includes a SHA-256 digest of all items shown to the voter. Replaying the saved ballots on the rebuilt inputs reproduced the exact evidence. Independent judgments can vary. The final ballot included six additional boundary candidates. One was accepted, and six of the original 90 candidates also gained unanimous support on the new ballot. The tables use the complete final ballot.

Each cell gives **errors / affected utterances**. Parentheses give the share of that provider's errors for the fix.

| Fix | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| False sentence split | 3 / 2 | 1 / 1 |
| Wrong case | 9 / 6 | 5 / 5 |
| Sound-alike | 9 / 5 | 5 / 5 |

| Split breakdown | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| At paragraph seam | 2 / 2 (66.7%) | 1 / 1 (100%) |
| In chunk | 1 / 1 (33.3%) | 0 / 0 (0%) |
| Remove | 2 / 2 (66.7%) | 1 / 1 (100%) |
| Replace with comma | 1 / 1 (33.3%) | 0 / 0 (0%) |

Each provider recorded four seams on three dev clips. Location and action describe the same errors. The remove-to-comma counts were 2 to 1 for Whisper and 1 to 0 for Parakeet.

| Intended case | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| Lowercase | 3 / 2 (33.3%) | 3 / 3 (60%) |
| Capitalized | 6 / 4 (66.7%) | 2 / 2 (40%) |
| All caps | 0 / 0 (0%) | 0 / 0 (0%) |

| Heard → intended words | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| One → one | 8 / 5 (88.9%) | 3 / 3 (60%) |
| One → many | 0 / 0 (0%) | 0 / 0 (0%) |
| Many → one | 1 / 1 (11.1%) | 1 / 1 (20%) |
| Many → many | 0 / 0 (0%) | 1 / 1 (20%) |

Both many-to-one cases were 2 → 1. The sole many-to-many count pair was 2 → 2 (Parakeet, one error on one clip, 100% of its many-to-many errors). The local `errors.json` contains the complete aligned spans. This sample cannot establish reliable rates for rare or unobserved directions.
