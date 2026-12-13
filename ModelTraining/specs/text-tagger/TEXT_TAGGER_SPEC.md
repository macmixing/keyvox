# English dictation baseline

Phase 1 measures both shipping Mac providers on 594 English dev recordings. The 215 test recordings have audio-checked references and provider captures for reference verification only. No test errors or scores enter this baseline.

## Sources and rights

[Source pins](../../datasets/text-tagger/sources.json) identify immutable revisions and SHA-256 digests. The [candidate manifest](../../datasets/text-tagger/clips.csv) identifies the source member, local split, panel batch, speaker key, YODAS2 interval in seconds and SHA-256 of each panel WAV. IDs refer to recordings, not transcript text. No audio, references, panel votes, model weights or individual provider outputs ship with this repository.

- [ESPnet YODAS2](https://huggingface.co/datasets/espnet/yodas2/blob/1b8ee741784192802c676d3a168eb5f6bbda5059/README.md), Li et al. The card distinguishes [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) original recordings from the [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) dataset. English `en000` audio only. Trimmed to continuous passages, without captions. Spoken introductions identify the presenter of the SVG annotation demo (Loredana), the hosts of Heal Talk Tuesdays and Organic Health Revelations, John of Marketing by John, and Parker of Animoplex. The keys group appearances by speaker and video, including intervals whose introduction falls outside the excerpt.
- [VoxPopuli](https://huggingface.co/datasets/facebook/voxpopuli/blob/42f01879c780b4a2e90ec0b4f616c2ece526e4f1/README.md), Wang et al. [Dataset files](https://github.com/facebookresearch/voxpopuli#license) are CC0 1.0. No upstream code or pretrained models used. © European Union – Source: European Parliament. The [Legal Notice](https://www.europarl.europa.eu/legal-notice/en) permits commercial reuse with attribution and requires a source link for excerpts. Use the [English validation and training shards](https://huggingface.co/datasets/facebook/voxpopuli/tree/42f01879c780b4a2e90ec0b4f616c2ece526e4f1/en) pinned in the manifest. The manifest retains the plenary session, date, speech time and speaker ID. Use the complete supplied segments.
- [Google FLEURS](https://huggingface.co/datasets/google/fleurs/blob/70bb2e84b976b7e960aa89f1c648e09c59f894dd/README.md), Conneau et al., CC BY 4.0. The English US metadata publishes no speaker IDs. **Every FLEURS clip is dev-only**, regardless of upstream partition. Count clips and hours only. Cross-corpus identity for these anonymous readers cannot be established.

## Cohorts

| Source | Dev clips | Dev speakers | Dev hours | Test clips | Test speakers | Test hours |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| YODAS2 | 9 | 3 | 0.066194 | 3 | 2 | 0.023167 |
| VoxPopuli | 183 | 122 | 0.644324 | 212 | 23 | 0.632996 |
| FLEURS | 402 | Not published | 1.245067 | 0 | Not published | 0.000000 |
| Total | 594 | 125 identified | 1.955586 | 215 | 25 identified | 0.656163 |

Hours use decoded frame counts before VAD. No identified speaker, source recording or WAV digest crosses splits. Membership is frozen by the clip IDs below.

### Sampling and exclusions

The plan leaves the minimum sample size open. This run targets at least 24 verified errors for each fix and each sound-alike direction per provider. The expanded dev sample deliberately favors difficult word sequences and pauses. Its shares describe this sample. They cannot estimate how often these errors occur in everyday dictation. Different readers may read the same FLEURS prompt.

- YODAS2 started with 362 introductions screened for speaker evidence and 37 possible intervals. Preliminary listening excluded 21 for continuity and nine for unresolved wording or segmentation. The seven original candidates and 38 additional non-overlapping passages come from the same five identified presenters. Each interval lasts 20–60 seconds.
- VoxPopuli validation supplied 1,753 rows, including 224 without usable speaker IDs. The original draw took one gold segment per identified speaker, 7–22 seconds, preferring multiple periods then duration closest to 13 seconds. Sorting by SHA-256 of speaker ID and reserving every third speaker assigned 47 speakers to dev and 23 to test. Expansion kept those assignments, added gold segments from the validation speakers and used additional identified speakers from training shards only for dev. The 361 additional test segments came from the reserved speakers before any output checks. Six had empty upstream prompts and required transcription from audio alone.
- FLEURS started with the first 16 distinct upstream dev prompt IDs with 7–15 second readings. The expanded pool uses 4–26 second readings from all three upstream partitions. All stay in local dev.
- For additional dev readings and speeches, screen provisional alignments to source transcripts for word-count changes, similar spelling or pronunciation and possible false splits. The screen used the shipping engines. For extra VoxPopuli training shards it used Parakeet first, followed by both providers for panel candidates. Later draws used Astra's first transcript as a candidate for independent audio verification after excluding 247 preliminary unresolved clips (128 FLEURS and 119 VoxPopuli). Only recordings submitted to both listeners enter the table.

| Source and split | Candidates | Continuity | Unresolved | Disagreement | Text | Accepted |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| YODAS2 dev | 28 | 10 | 4 | 5 | 0 | 9 |
| YODAS2 test | 17 | 7 | 1 | 5 | 1 | 3 |
| VoxPopuli dev | 293 | 0 | 91 | 15 | 4 | 183 |
| VoxPopuli test | 384 | 0 | 127 | 43 | 2 | 212 |
| FLEURS dev | 573 | 0 | 72 | 75 | 24 | 402 |

Exclusions are mutually exclusive in table order. Continuity covers music, cuts or multiple speakers on YODAS2. Unresolved covers uncertain words or segmentation. Disagreement means different normalized word sequences. Text means the reference lacked unanimous text approval.

### Reference gate

Two separate listening sessions check words and segmentation in context and replay sound-alikes. They transcribe YODAS2 from scratch and check available candidates for the other recordings. Require both to resolve all words and agree after case folding and apostrophe normalization. Three separate text sessions compare the first listener’s rendering with both raw transcripts. Require three affirmative votes, allowing harmless style variation outside the target fixes. Text votes cannot resolve uncertain speech.

GPT-6.3 Astra supplied the first listen and first text vote. Claude supplied a text vote only. Gemini 4 Neon supplied the second listen or second text vote for the batches below. When Gemini reached its quota, fresh Astra sessions took over the remaining checks and revised judgments without access to other votes. Those checks have less model diversity. The same agreement rules apply throughout.

| Stage | Batches with Gemini | Batches with a second Astra session |
| --- | --- | --- |
| Listening | base, long, dev01–dev10, held0–held3, moreheld0–moreheld3 | dev11–dev14, moreheld4–moreheld5 |
| Reference text | base, long, dev01–dev08, held0–held3, moreheld0–moreheld1 | dev09–dev14, moreheld2–moreheld5 |
| Dev errors | base, long | dev01–dev14 |

## Measurement

The [Mac CLI](../../../Tools/KeyVoxEvalRunner/README.md) decodes the same WAV for both shipping services. Whisper Base loaded its Core ML encoder. Parakeet used the catalog's Core ML v3 EncoderInt4, decoder, preprocessor and JointDecisionv3. The runner preserves paragraphs, inline output, raw UTF-16 seam offsets and language metadata. It processes paragraph output with the Mac health-routed analyzer, no personal dictionary or hints, multiline lists and no Caps Lock.

[Mac onboarding](../../../macOS/Views/Onboarding/OnboardingView.swift) stores the selected dictation language. The [service registry](../../../macOS/App/AppServiceRegistry.swift) calls `updateLanguage` with that setting. The runner now uses the same setter with English (`en`). On the original 31 dev clips, automatic detection returned 24 English and seven other language codes. Selecting English returned 31 English codes. On the full dev set Whisper returned English on all 594 clips and Parakeet supplied no language code.

Unchanged words and boundaries are keep decisions. The unchanged sound-alike span is the original sequence. Neither contributes an error. The unit is one verified error in today's processed text. Match Unicode letters and digits with internal apostrophes, ignoring case for alignment. Minimize word edits, preferring more exact matches on ties. The three panelists independently judge the resulting candidates in context. Count only unanimous positives. This conservative count omits disputed labels and errors without a usable alignment.

- **Boundary** counts a false sentence ending. Map back to the original paragraph text. A double newline denotes a seam. Otherwise it is in-chunk. The intended gap determines `remove` or `replace_with_comma`. When the following word differs, use the neighboring matches to locate the reference span and require unanimous agreement on the repair. Skip ellipses and genuine endings.
- **Casing** counts an aligned word with incorrect case. Record its intended action as `lowercase`, `capitalized` or `all_caps`. A false split and wrong case can co-occur. Exclude mixed-case targets and words after ellipses.
- **Sound-alike** counts a whole substituted sequence with the same or nearly the same pronunciation. Store both word arrays, zero-based start indices and exact lengths. Empty sides, numeric rendering, spelling styles and unrelated recognition errors do not count. Each unequal-length phrase counts once. Directions run from heard to intended.

## English dev results

Of 2,716 proposed events, 1,439 received three matching positive judgments, 671 split the panel and 606 received none. The verified errors affected 463 distinct clips. A clip can contribute to multiple rows. Each batch carries a SHA-256 digest of the evidence. Replaying the saved ballots against the rebuilt sources and original captures reproduced every counted span. On a second pass over the same recordings, Whisper changed the case of one word on each of 2 clips. Parakeet reproduced all 594 outputs exactly. The tables use the first English-selected captures throughout.

Each cell gives **errors / affected utterances**. Percentages use the provider's total for that fix unless otherwise specified.

| Fix | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| False sentence split | 127 / 104 | 102 / 83 |
| Wrong case | 302 / 177 | 241 / 166 |
| Sound-alike | 396 / 289 | 271 / 214 |

| Split breakdown | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| At paragraph seam | 63 / 51 (49.6%) | 72 / 62 (70.6%) |
| In chunk | 64 / 59 (50.4%) | 30 / 26 (29.4%) |
| Remove | 56 / 49 (44.1%) | 61 / 55 (59.8%) |
| Replace with comma | 71 / 64 (55.9%) | 41 / 36 (40.2%) |

Whisper recorded 75 raw paragraph seams on 60 clips. Parakeet recorded 84 on 71 clips. Location and action describe the same errors. The remove-to-comma counts were 56 to 71 for Whisper and 61 to 41 for Parakeet.

| Intended case | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| Lowercase | 172 / 118 (57.0%) | 177 / 131 (73.4%) |
| Capitalized | 129 / 70 (42.7%) | 64 / 42 (26.6%) |
| All caps | 1 / 1 (0.3%) | 0 / 0 (0.0%) |

| Heard → intended words | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| One → one | 182 / 139 (46.0%) | 134 / 114 (49.4%) |
| One → many | 67 / 66 (16.9%) | 44 / 43 (16.2%) |
| Many → one | 80 / 75 (20.2%) | 59 / 57 (21.8%) |
| Many → many | 67 / 64 (16.9%) | 34 / 34 (12.5%) |

For the length pairs below, each percentage uses the corresponding direction as denominator. The local `errors.json` retains the complete aligned spans.

| Phrase lengths | Whisper Base | Parakeet v3 |
| --- | ---: | ---: |
| 1 → 2 | 64 / 63 (95.5%) | 42 / 41 (95.5%) |
| 1 → 3 | 3 / 3 (4.5%) | 2 / 2 (4.5%) |
| 2 → 1 | 73 / 69 (91.2%) | 58 / 57 (98.3%) |
| 2 → 2 | 36 / 34 (53.7%) | 23 / 23 (67.6%) |
| 2 → 3 | 10 / 10 (14.9%) | 3 / 3 (8.8%) |
| 2 → 4 | 1 / 1 (1.5%) | 0 / 0 (0.0%) |
| 3 → 1 | 7 / 7 (8.8%) | 1 / 1 (1.7%) |
| 3 → 2 | 11 / 11 (16.4%) | 6 / 6 (17.6%) |
| 3 → 3 | 4 / 4 (6.0%) | 2 / 2 (5.9%) |
| 4 → 3 | 1 / 1 (1.5%) | 0 / 0 (0.0%) |
| 4 → 4 | 2 / 2 (3.0%) | 0 / 0 (0.0%) |
| 5 → 2 | 1 / 1 (1.5%) | 0 / 0 (0.0%) |
| 6 → 3 | 1 / 1 (1.5%) | 0 / 0 (0.0%) |

## Frozen membership

Dev IDs

```text
f01 f02 f03 f05 f06 f07 f08 f09 f10 f1002 f1017 f1024 f1025 f1036 f1039 f1060 f1064 f1076 f1085 f1090
f1091 f1113 f1118 f1123 f1133 f1137 f1144 f1148 f1150 f1153 f1154 f1155 f1162 f1169 f1173 f1174 f1178
f1193 f1196 f12 f1204 f1206 f1208 f1209 f1215 f1229 f1231 f1240 f1249 f1252 f1253 f1261 f1264 f1270 f1275
f1277 f1278 f1281 f1288 f1289 f1291 f1300 f1306 f1329 f1335 f1338 f1342 f1350 f1354 f1377 f1380 f1385
f1388 f14 f1420 f1458 f1462 f1468 f1483 f1498 f15 f1501 f1512 f1522 f1523 f1531 f1536 f1540 f1555 f1565
f1570 f1587 f1595 f1614 f1634 f1643 f1649 f1656 f1673 f1677 f1682 f1684 f1688 f1696 f1701 f1704 f1708
f1714 f1715 f1719 f1720 f1734 f1740 f1756 f1762 f1784 f1787 f1800 f1808 f1813 f1834 f1835 f1845 f1856
f1859 f1885 f1888 f1919 f1928 f1934 f1949 f1962 f1964 f2008 f2036 f2047 f2055 f2062 f2073 f2077 f2078
f2080 f2086 f2088 f2097 f2103 f2109 f2124 f2126 f2133 f2136 f2139 f2144 f2146 f2148 f2160 f2166 f2177
f2193 f2197 f2208 f2215 f2220 f2225 f2234 f2252 f2264 f2268 f2285 f2316 f2320 f2332 f2357 f2364 f2377
f2379 f2410 f2411 f2426 f2448 f2459 f2473 f2476 f2482 f2487 f2497 f2519 f2525 f2549 f2572 f2589 f2590
f2609 f2621 f2678 f2682 f2693 f2702 f2706 f2714 f2723 f2734 f2764 f2810 f2814 f2822 f2831 f2876 f2895
f2911 f2923 f2940 f2954 f2969 f2997 f2999 f3013 f3020 f3026 f3050 f3069 f3085 f3101 f3102 f3113 f3116
f3118 f3119 f3139 f3149 f3151 f3158 f3165 f3173 f3210 f3213 f3252 f3285 f3289 f3299 f3315 f3343 f3345
f3348 f3372 f3373 f3380 f3407 f3430 f3432 f3441 f3453 f3458 f3464 f3476 f3478 f3488 f3494 f3520 f3527
f3555 f3563 f3566 f3582 f3583 f3621 f3629 f3681 f3682 f3738 f3743 f3774 f3781 f3788 f3796 f3803 f3811
f3814 f3833 f3851 f3864 f3866 f3870 f3885 f3900 f3916 f3923 f3934 f3957 f3965 f3975 f3976 f3977 f3982
f3983 f4019 f4021 f4023 f4034 f4036 f4037 f4047 f4059 f4068 f4071 f4072 f4073 f4076 f4082 f4103 f4104
f4116 f4131 f4141 f4153 f4163 f4164 f4175 f4184 f4186 f4189 f4199 f4200 f4204 f4209 f4210 f4211 f4216
f4218 f4220 f4221 f4228 f4231 f4236 f4245 f4249 f4267 f4270 f4271 f4289 f4290 f4297 f4298 f4300 f4301
f4309 f4311 f4316 f4317 f4318 f4322 f4333 f4340 f4343 f4353 f4361 f4362 f4364 f4369 f4376 f4382 f4385
f4386 f4393 f4400 f4404 f4407 f4414 f4416 f4433 f4438 f4446 f4448 f4452 f4453 f4465 f4481 f4483 f4488
f4490 f4491 f4493 f4496 f4497 f4499 f4502 f4508 f4511 f4512 f4519 f4526 f4531 f4536 f4537 f4550 f4552
f4557 f4570 f4575 f4580 f4583 f4585 v00 v03 v04 v07 v1028 v1033 v1043 v1046 v1063 v1098 v1134 v1145 v1151
v1153 v1165 v1203 v1204 v1213 v1228 v1239 v1317 v1363 v1381 v1412 v1420 v1448 v1475 v1492 v1507 v1531
v1549 v1557 v1565 v1625 v1678 v1707 v1712 v1732 v1766 v1768 v1786 v1878 v1913 v1918 v1924 v1930 v1959
v1972 v1978 v2002 v2017 v21 v22 v24 v25 v30 v31 v40 v43 v45 v52 v54 v60 v69 vp0_1093 vp0_1117 vp0_1120
vp0_1145 vp0_1197 vp0_1250 vp0_1260 vp0_1297 vp0_1390 vp0_1425 vp0_1431 vp0_1481 vp0_1586 vp0_1650
vp0_1671 vp0_1806 vp0_1841 vp0_1849 vp0_1894 vp0_1925 vp0_1972 vp0_1975 vp0_2098 vp0_2157 vp0_218
vp0_2312 vp0_233 vp0_2401 vp0_2523 vp0_2537 vp0_2563 vp0_258 vp0_2620 vp0_2644 vp0_2689 vp0_2824 vp0_286
vp0_2877 vp0_2892 vp0_3070 vp0_3081 vp0_3143 vp0_3316 vp0_3318 vp0_34 vp0_3709 vp0_3754 vp0_3774 vp0_3844
vp0_3955 vp0_399 vp0_4111 vp0_414 vp0_438 vp0_4610 vp0_4617 vp0_4724 vp0_4727 vp0_4732 vp0_4764 vp0_4765
vp0_5037 vp0_5065 vp0_5125 vp0_515 vp0_5173 vp0_5194 vp0_5251 vp0_5309 vp0_5354 vp0_5549 vp0_566 vp0_5660
vp0_5670 vp0_5723 vp0_5925 vp0_5999 vp0_6 vp0_6057 vp0_665 vp0_670 vp0_697 vp0_699 vp0_745 vp0_783
vp1_1199 vp1_1228 vp1_1352 vp1_1808 vp1_187 vp1_2106 vp1_217 vp1_2428 vp1_2436 vp1_256 vp1_2823 vp1_2853
vp1_289 vp1_3034 vp1_3048 vp1_3638 vp1_4039 vp1_409 vp1_4390 vp1_457 vp1_4849 vp1_5328 vp1_726 vp1_912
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
