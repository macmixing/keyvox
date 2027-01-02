# Tools

Maintainer and contributor utilities live here. These scripts are optional for app runtime, but useful for debugging, release prep, and quality gates.

## Prerequisites

- macOS with Xcode command line tools (`xcrun`, `swiftc`, `xcodebuild`).
- Accessibility permission for AX inspection scripts (`ExploreAX*.swift`).
- For pronunciation regeneration: `curl`, `make`, and optionally `phonetisaurus` binaries.

## Accessibility Inspection

### `ExploreAX.swift`

Deep inspection for the **current frontmost app** to debug KeyVox paste-target verification behavior.

Examples:

```bash
swift Tools/ExploreAX.swift --prompt
swift Tools/ExploreAX.swift --max-depth 20 --max-nodes 12000 --machine
```

### `ExploreAXApps.swift`

Multi-app AX scanner for a list of running app names.

Examples:

```bash
swift Tools/ExploreAXApps.swift --apps "Xcode,Safari,Slack" --prompt
swift Tools/ExploreAXApps.swift --apps "Claude,Codex,Windsurf,Cursor" --max-depth 24 --max-nodes 100000
```

Notes:

- Matches app `localizedName` (case-insensitive exact name match).
- Does not launch apps; only scans apps that are already running.

### `ObservePasteAXNotifications.swift`

Live AX observer for a running app process. Useful for debugging whether paste flows emit
`AXValueChanged` / selection notifications that menu-fallback verification depends on.

Examples:

```bash
swift Tools/ObservePasteAXNotifications.swift --app "Slack" --trigger cmdv --duration 3
swift Tools/ObservePasteAXNotifications.swift --app "Slack" --trigger menu --duration 3
```

### `ExplorePasteSignal.sh`

Batch probe harness for paste-signal timing. Runs repeated trials, triggers paste, and captures
`ExploreAX` dumps at configurable delays into `/tmp/paste-signal-probe` (or custom `--out-dir`).

Examples:

```bash
Tools/ExplorePasteSignal.sh --app "Slack" --mode cmdv --trials 3
Tools/ExplorePasteSignal.sh --app "Slack" --mode menu --delays "0.05 0.10 0.20 0.40 0.80 1.20"
```

## Pronunciation Pipeline

### `Pronunciation/build_lexicon.sh`

Regenerates pinned pronunciation resources:

- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/lexicon-v1.tsv`
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/common-words-v1.txt`
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/other-words-v1.txt`
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/known-words-v1.txt`
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/hashed-words-v1.tsv`
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/letter-sounds-v1.tsv`
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/sources.lock.json`

The tools read the resource location from `Pronunciation/resource-path.txt`.
The common words are the smallest size level of SCOWL 1, the words English uses most.
The other words are those of its larger levels that the lexicon lacks, such as British spellings.
The known words are those of its middle levels that the lexicon has no phonemes for.
`Pronunciation/filter_words.py` applies the typing models’ pinned
English exclusion list to the lexicon and every word list before hashing and running quality gates. It
also leaves out the words built on those terms (`Pronunciation/built_words.py`), the words SCOWL notes
as offensive, and the hashes in `Pronunciation/added_exclusions.txt`. In the other and known words it
looks inside each word too. The words removed from the lexicon keep their pronunciations in a form only
the word itself opens, so dictation writes them as heard.

### `Pronunciation/train_letter_sounds.py`

Learns the letter-to-sound rules for words the lexicon has no phonemes for from the lexicon rows that
do have them, and leaves out every row whose letters hold an excluded term or spell a hashed word. The
same lexicon always gives the same file. Record its row count and SHA-256 in `sources.lock.json` when it changes.

```bash
python3 -B Tools/Pronunciation/train_letter_sounds.py
# How well rules learned without every 20th word pronounce those words
python3 -B Tools/Pronunciation/train_letter_sounds.py --report-accuracy 20
```

### `Pronunciation/train_g2p.sh`

Trains/applies G2P on OOV words from a word list and emits KeyVox signature output.

```bash
Tools/Pronunciation/train_g2p.sh --cmudict /path/to/cmudict.dict --word-list /path/to/words.txt --output /tmp/oov.tsv
```

### `Pronunciation/verify_licenses.sh`

Verifies pronunciation source/license policy against:

- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/sources.lock.json`
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/LICENSES.md`
- `THIRD_PARTY_NOTICES.md`

### `Pronunciation/benchmarks/run_quality_gates.sh`

Builds benchmark evaluator and enforces pronunciation quality gates (coverage, hit rate, false positives, latency).

```bash
Tools/Pronunciation/benchmarks/run_quality_gates.sh --repo-root "$(pwd)"
```

## Name Lists

### `FirstNames/write_first_names.py`

Writes the common first names `KeyVoxLinguistics` bundles as `first_names.txt` from the two census files pinned in
`FirstNames/sources.lock.json`, without names on the typing models' pinned English exclusion list.

```bash
python3 -B Tools/FirstNames/write_first_names.py <census folder> <exclusions> <output file>
```

## Predictive Keyboard Models

### `KeyVoxTypingModels/`

Builds the English dictionary, correction and completion rankers, autocorrect decision model,
and accent overlay the predictive keyboard bundles, from pinned public sources, and trains the
rankers on simulated typing mistakes measured from ITE. With `--language`, builds the same files
for German, Spanish, or French from `KeyVoxLanguageModel`'s build of the language, with rankers
trained on simulated typing. See `Tools/KeyVoxTypingModels/README.md`.

```bash
PYTHON=<data-dir>/venv/bin/python Tools/KeyVoxTypingModels/build_typing_models.sh <data-dir>
PYTHON=<venv>/bin/python Tools/KeyVoxTypingModels/build_typing_models.sh <data-dir> --language de --language-file <language.json>
```

### `KeyVoxTypingHarness/`

Types sentences through the predictive keyboard with simulated fingers and scores what comes out:
`plan` writes a reproducible plan of taps, `evaluate` scores autocorrection, completions, and next
words word by word, and `compare` types the plan through the keyboard's typing session, beside
Apple's keyboard's results for the same taps when given. `--language <id>` on `plan` (or
`evaluate` from a corpus) types a bundled typing language other than English: the plan names it,
its taps aim at that language's letter layout, its sentences are those its keys can type (a letter
only a held popup offers, such as German "ß", is picked from it exactly), `evaluate`, `compare`, and
`tune` type it in that language (`tune` refuses plans that name different languages), and `compare`
also says how many words come out with the capitals the corpus writes them with, such as German
nouns. In `compare`, a tap on a language's accent key types what the keyboard's accent key would
(`AccentKey`).
Without `--language`, plans and scores are English's as before. `swipe-lexicon --language <id>`
writes a language's swipe lexicon, and `swipe-accuracy --language <id> [--letter-layout <name>]`
decodes recorded swipes through that language's swipe model on one of its layouts.

```bash
swift run -c release --package-path Tools/KeyVoxTypingHarness KeyVoxTypingHarness \
  plan --corpus <sentences.txt> --language de --sentences 400 --noise 0.25 --output <plan.json>
```

## Update Feed

### `UpdateFeed/configure_local_feed.sh`

Sets/clears/shows a local update-feed override used by update checks.

Examples:

```bash
Tools/UpdateFeed/configure_local_feed.sh set <owner> <repo>
Tools/UpdateFeed/configure_local_feed.sh show
Tools/UpdateFeed/configure_local_feed.sh clear
```

Override path:

- `~/Library/Application Support/KeyVox/update-feed.override.json`

## Coverage Quality Gate

### `Quality/check_core_coverage.sh`

Checks allowlisted core-file coverage from an `.xcresult` bundle.

```bash
Tools/Quality/check_core_coverage.sh /tmp/keyvox-tests.xcresult
```

Optional threshold override:

```bash
CORE_COVERAGE_THRESHOLD=85 Tools/Quality/check_core_coverage.sh /tmp/keyvox-tests.xcresult
```

### `Quality/coverage_summary.sh`

Builds a markdown coverage summary (overall app + core aggregate + lowest-coverage core files),
useful for CI step summaries.

```bash
Tools/Quality/coverage_summary.sh /tmp/keyvox-tests.xcresult
```

## Test Suites

### `Quality/run_package_tests.sh`

Runs the tests of every package under `Packages/` that has any. Every package runs even after one
fails, and the failures are listed at the end. The packages that search whole dictionaries run
optimized, beside the others. An optional argument replaces the default build folder.

```bash
Tools/Quality/run_package_tests.sh
```

### `Quality/start_test_simulator.sh`

Starts the newest iOS runtime's iPhone 17 simulator without the system services the KeyVox tests
never use, and prints its identifier. CI runs the iOS tests on it. The choice of services stays with
that simulator until its `disabled.plist`, which the script writes, is removed.

A service belongs in the script's list only if the simulator runs quietly without it: some services
that stay on retry a missing one without pause, which stalls a CI machine. After a start, the
simulator's `launchd.log`, beside `disabled.plist`, shows such retries as repeated `failed lookup`
lines.

```bash
Tools/Quality/start_test_simulator.sh
```

### `Quality/changed_areas.sh`

Reads changed file paths, one a line, and prints whether each CI test suite can be affected by them.
A path it does not know affects every suite.

```bash
git diff --name-only --no-renames origin/main | Tools/Quality/changed_areas.sh
```

## Swipe Model

### `KeyVoxSwipeModel/`

Python tools that train, tune, export, and measure KeyVox's swipe typing model: a
layout-agnostic neural encoder trained on the MIT-licensed swipe.futo.org recordings, decoded
against the keyboard's swipe lexicon (its dictionary and swipe vocabulary), and exported as
the flat fp16 weights the predictive keyboard package bundles. Data and trained weights stay
outside the repository. [`KeyVoxSwipeModel/README.md`](KeyVoxSwipeModel/README.md) documents
the data, the bundled English model's training and tuning, the French and Spanish model's
fine-tune on English swipes moved onto their layouts and German's on English swipes made into
German words, how accuracy is measured with
`KeyVoxTypingHarness swipe-accuracy` in each typing language, the experiments and their results,
and the weight file format.

```bash
cd Tools/KeyVoxSwipeModel
<data-dir>/venv/bin/python train.py <data-dir> <run> --extra
<data-dir>/venv/bin/python evaluate.py <data-dir> <run> <unigrams.tsv> --split val
```

## Speak Voices

### `KeyVoxVoiceCreation/`

Swift command-line tool that makes a KeyVox Speak voice from a recording of a person speaking:
it finds the passages in a recording, encodes a prepared source recording of up to 20 seconds
into the voice prompt file the app downloads, and speaks text with it through the app's own
Speak runtime so the voice can be heard before it ships. It downloads the engine and voice encoder from `KeyVoxTTS`'s
`PocketTTSModelSource`, the list the app installs from.
[`KeyVoxVoiceCreation/README.md`](KeyVoxVoiceCreation/README.md) documents recording and every
step.

```bash
cd Tools/KeyVoxVoiceCreation
swift run KeyVoxVoiceCreation takes <recording>
swift run KeyVoxVoiceCreation make <source> --out <folder>
swift run KeyVoxVoiceCreation speak <folder>/audio_prompt.bin --out <folder>/preview.wav [--seed <number>]
```
