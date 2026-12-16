# English dictation training data

Run on macOS from the checkout root. To reproduce the pinned Phase 5 shards, run the data generation commands at revision `f5797043`. Use the current training and evaluation tools with those shards. A fresh build at the current revision preserves boundary and casing pairings. It draws no sound-alike substitutions and spreads the corrupted windows over boundary and casing templates only, so its rows and manifest differ from the pinned shards. The [spec](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md#calibration-and-replay) records both distributions.

Use the [corpus build](../Pronunciation/TextTagger/README.md), including its pinned CMUdict, exclusion sources and `windows.jsonl`. The [input manifest](../../ModelTraining/datasets/text-tagger/english.json) pins the source lock, windows and saved Phase 1 error files. Keep `random/{dev,test}.jsonl` alongside them. Only text and metadata are read.

```sh
tool=Tools/KeyVoxTextTaggerTraining
work=ModelTraining/artifacts/text-tagger/training
python3.13 -m venv "$work/venv"
py="$work/venv/bin/python"
"$py" -m pip install -r "$tool/requirements.txt"
"$py" -B "$tool/inventory.py"
"$py" -B "$tool/tokenizer.py"
"$py" -B "$tool/corpus_counts.py"
xcrun swiftc -O Tools/Pronunciation/TextTagger/EnglishWindows.swift -o "$work/english-sentences"
"$py" -B "$tool/select_text.py" "$work/english-sentences"
"$py" -B "$tool/build.py"
"$py" -B -m unittest discover -s "$tool"
```

- `inventory.py` checks the frozen references and indexes window byte offsets by length. Rebuild it if the corpus changes.
- `tokenizer.py` writes the local SentencePiece model and [runtime vocabulary](../Models/text-tagger/tokenizer.bin). The binary starts with ASCII `KVU1` and a little-endian UInt32 count. Each ID in order has a one-byte SentencePiece type, one-byte UTF-8 length, little-endian Float32 score and piece bytes. Use identity normalization, a dummy leading space, escaped spaces, preserved whitespace and byte fallback. There are no BOS or EOS IDs.
- `corpus_counts.py` learns frequency, casing and clause statistics from the full clean pool. `select_text.py` resegments within source windows at sentence breaks, samples lengths using dev aggregates, checks exclusions again and writes `dictation.jsonl`. The [selection](../../ModelTraining/datasets/text-tagger/selection.json) pins this input and its offset index.
- [Context weights](../../ModelTraining/datasets/text-tagger/contexts.json) apply capped, smoothed log ratios to eligible corruptions. To recalibrate, use `profile_contexts.py --manifest <original-shards.json> before-contexts.json` on the original Phase 3 shards, then `profile_contexts.py --teacher <original-teacher.predictions.json> dev-contexts.json` and `context_weights.py` with the model environment below. Only aggregate feature counts enter the ratios. Reproduction uses the committed weights directly.
- `build.py` uses [corruption.json](../../ModelTraining/datasets/text-tagger/corruption.json) to allocate dev error combinations across the shuffled selection. Random dev supplies the joint fix counts. Only substitute a targeted boundary with the same casing requirement. Targeted dev supplies the casing actions. Frozen sound-alike errors are left out. The [report](../../ModelTraining/datasets/text-tagger/calibration.json) records dev and measured training counts. Joint keys are boundary and casing counts per affected window, in that order. The pinned Phase 5 report predates the removal of sound-alikes and also counts them.
- Rebuild the data stages for a new corpus. Keep generated JSONL, inventories and the SentencePiece model local. Track the manifests.

## Reading the training set

Read [shards.json](../../ModelTraining/datasets/text-tagger/shards.json) and mix the rows of every listed shard when training. `base` covers every source offset once. The pinned Phase 5 manifest also lists `additional`, distinct variants built for the retired sound-alike labels. `examples.entries` reads both lists. The manifest pins compressed byte lengths, SHA-256 digests, rows and clean and heard word totals. Each local file is `$work/shards/<sha256>.jsonl.gz`. Use `shards.read(entry)` to check its bytes and stream the rows. Only the files named by this manifest belong to the current build.

The build checks the pinned inventory and references, then indexes eligible sites using the corruption rules. When two rows have the same inline input, preserve the clean row and redraw the conflicting edit. If the original has no alternative, transfer the full edit combination to a clean window. The final pass reopens the shards and checks hashes, coverage of every original offset, unique inline inputs, both replays, reference overlap and the emitted label mix against both the allocation and the original raw random templates before publishing the manifest.

## Reading a training row

`offset` locates the original JSON line in the selected `dictation.jsonl` by byte. Feed only the corrupted inline `text` to the encoder. All indices address zero-based Phase 2 words in that string. `seams` lists the first word after each paragraph break for measurement and replay. `boundary` stores word/action pairs. `casing` is dense with null for masked words. Mixed-case spellings receive keep labels. Rows in the pinned Phase 5 shards also carry `sound` and `keep_original` labels for the retired sound-alike head. Training ignores them. Replay all positive edits right to left on both inline and reconstructed paragraph text, preserving bytes outside the edits.

See the [spec](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md#english-training-data) for source exclusions, sampling and measured results.

## English teacher and student

Use a fresh ignored `phase5` directory on Apple silicon with space for the frozen endpoint states, targets and checkpoints. The pinned [mmBERT-small revision](https://huggingface.co/jhu-clsp/mmBERT-small/tree/abc32620dd4f6ab06f5fbe905dc25f310618e09f) supplies the teacher. Run each stage after the preceding stage succeeds.

```sh
tool=Tools/KeyVoxTextTaggerTraining
work=ModelTraining/artifacts/text-tagger
run="$work/phase5"
python3.13 -m venv "$run/env"
py="$run/env/bin/python"
"$py" -m pip install -r "$tool/requirements-model.txt"
curl -fsSL 'https://huggingface.co/jhu-clsp/mmBERT-small/resolve/abc32620dd4f6ab06f5fbe905dc25f310618e09f/{config.json,tokenizer.json,pytorch_model.bin}' -o "$run/#1"
"$py" -B "$tool/examples.py"
"$py" -B "$tool/mmbert.py"
"$py" -B "$tool/fit.py" teacher
"$py" -B "$tool/select_epoch.py" teacher
"$py" -B "$tool/fit.py" targets
"$py" -B "$tool/fit.py" student
"$py" -B "$tool/select_epoch.py" student
"$py" -B -m unittest discover -s "$tool" -p distillation_test.py
```

Only the dev curves select checkpoints.

`examples.py` checks both tokenizers, teacher weights, input lineage and shard digests. It aligns word endpoints independently for each encoder. The student copies the teacher's profile and starts a fresh input embedding. `mmbert.py` compares against Transformers, then caches the frozen trunk by shard digest. Only reuse these caches for the same input pins and encoder. Teacher and student runs checkpoint after each shard. With unchanged inputs and settings, use `--resume` and the same `--epoch` to restart a pass. Selection continues from the current best optimizer state while mean average precision over four dev series improves. Keep the best complete epoch. Generate its targets before distillation. The [spec](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md) describes the objective and numerical comparison.

## Dev curves

Keep the verified dev captures in `random/capture/`. `dev.py` and `dev_inputs.py` use only recorded dev text and reject other splits. `curves.py` scores each training head independently against Phase 1 labels. `replay_trials.py`, `operating_point.py` and `report.py` hold the schema 4 search behind the v1 and v2 thresholds: strict 0.001 cutoffs for removal, comma and casing with at least four full recoveries per harmful edit, checked edit by edit in Swift. Run that search at revision `fe445bf8`, whose `tune.py` also writes its `proposals.json` and whose runtime reads schema 4.

## Dictation heads

The shipped model keeps the student's encoder and replaces its heads with two small ones: one judges the sentence periods an engine wrote, the other the capitals it wrote inside a sentence. Both read only the text. `dictation_heads.py` fits them on real dictation and chooses their cut-offs on the audio-checked dev recordings, whose speakers they never trained on. Write the speech sets, capture them with both engines through [KeyVoxEvalRunner](../KeyVoxEvalRunner/README.md), check the period labels with the open model, then fit, export and replay. Set `DEVELOPER_DIR` to Xcode’s Developer directory. The label check needs Apple silicon and its own environment.

```sh
speech="$work/dictation-speech"
exporter=Tools/KeyVoxTextTaggerRuntime/export.py
"$py" -m pip install pyarrow==26.0.1 soundfile==0.14.0
"$py" -B "$tool/voxpopuli_speech.py" "$speech/voxpopuli" "$voxpopuli"/*.parquet
"$py" -B "$tool/librispeech_speech.py" "$speech/librispeech" "$librispeech_pc" "$librispeech"/*.parquet
"$py" -B "$tool/ami_speech.py" "$speech/ami" "$ami_annotations" "$ami_recordings"
"$py" -B "$tool/icsi_speech.py" "$speech/icsi" "$icsi_transcripts" "$icsi_recordings"
(cd Tools/KeyVoxEvalRunner && xcrun swift build -c release --scratch-path /tmp/keyvox-eval)
for source in voxpopuli librispeech ami icsi; do
  for set in train proof; do
    /tmp/keyvox-eval/release/KeyVoxEvalRunner "$speech/$source/$set.jsonl" "$speech/$source/$set-capture" \
      "$whisper/ggml-base.bin" "$parakeet" Tools/Models
  done
done
pairs() { for source in voxpopuli librispeech ami icsi; do
  [ -s "$speech/$source/$2.jsonl" ] && printf '%s\n' "$1" "$speech/$source/$2-capture" "$speech/$source/$2-references.json"
done; }
python3.14 -m venv "$work/checks-venv"
"$work/checks-venv/bin/python" -m pip install -r "$tool/requirements-checks.txt"
"$py" -B "$tool/label_checks.py" $(pairs --captures train) --out "$run/period-questions.json"
"$work/checks-venv/bin/python" -B "$tool/open_model_likelihood.py" "$run/period-questions.json" "$run/period-scores.json"
jq -s 'map({(.id): {text: .gold_text, speaker: (if .speaker == null then "\(.source):\(.id)"
  elif (.speaker | test(":")) then .speaker else "\(.source):\(.speaker)" end)}}) | add' \
  "$work/random/dev.jsonl" > "$run/panel-references.json"
"$py" -B "$tool/dictation_heads.py" $(pairs --train train) --checks "$run/period-scores.json" \
  --dev "$work/random/capture" "$run/panel-references.json"
"$py" -B "$exporter" "$work/runtime" --checkpoint "$run/student.npz" \
  --head "$run/dictation-heads.npz" --thresholds "$run/thresholds.json"
cp "$work/runtime/"{tagger-v1.kvdt,tagger_config.json,apostrophes-en.txt,tokenizer.bin} Tools/Models/text-tagger/
```

- `voxpopuli_speech.py`, `librispeech_speech.py`, `ami_speech.py` and `icsi_speech.py` write the recordings of the pinned sources in [dictation-speech.json](../../ModelTraining/datasets/text-tagger/dictation-speech.json), and for each of two sets a KeyVoxEvalRunner manifest and a references file. `speech_clips.py` decides the set from the speaker: `proof` holds the pinned held-out speakers and `train` the rest. A speaker of the audio-checked recordings in [clips.csv](../../ModelTraining/datasets/text-tagger/clips.csv) is in neither. ICSI has no proof speakers, and `icsi_speech.py` reads its compressed recordings with `ffmpeg` from the path. LibriSpeech keeps the 3,000 proof readings with the lowest SHA-1 of their clip ID.
- A references file maps each clip ID to its human `text` and `speaker`. A captures folder is KeyVoxEvalRunner's output, the unchanged text each shipping engine hands to the tagger. Repeat `--train` and `--dev` to pool sources. The dev pair is the audio-checked dev captures and their corrected text.
- `mark_labels.py` labels each sentence period. It stays when the reference ends a clause there, with any mark that parts two clauses, or when the engine misheard the words around it and a clause ends nearby. A period the reference does not cover is left out. `capital_labels.py` labels each capital from the same word in the reference, or from the words in its place when it was misheard. A period the reference lacks has one of two classes, by whether the reference also writes the next word small.
- A reference often runs two spoken sentences together, so its period labels alone teach the head to join real sentences. `label_checks.py` writes both readings of every period the reference lacks, the engine's words and the reference's own, and `open_model_likelihood.py` scores each with the pinned open model: with the period, joined by a space and joined by a comma. `dictation_heads.py` trusts the label only when a joined reading is likelier by its margin over both readings, and otherwise trains the head to keep that period. The capital head needs no check and learns from the capitals the runtime judges.
- `dictation_heads.py` scores the dev recordings under exact W8A32 quantization against their corrected text. The cut-off of a head is the lowest one at which the share of right edits over both engines reaches its target and, within each source of dev speech alone, its floor. A source is the part of a speaker's name before the colon, so read sentences cannot carry a head that is wrong on spontaneous speech. A head that no cut-off makes right often enough on every source gets a cut-off of one and edits nothing. It prints the edits that were right and wrong and the share fixed on each engine and source.

Replay the dev recordings through the Swift runtime. Score the proof speakers once, after the cut-offs are frozen:

```sh
"$py" -B "$tool/dev.py"
/tmp/keyvox-eval/release/TaggerReplay Tools/Models "$run/captures.json" "$run/dev.replay.json"
"$py" -B "$tool/replay_report.py" "$run/panel-references.json" --replay "$run/captures.json" "$run/dev.replay.json"
for source in voxpopuli librispeech ami; do
  jq -s add "$speech/$source/proof-capture"/*.json > "$run/proof-$source.json"
  /tmp/keyvox-eval/release/TaggerReplay Tools/Models "$run/proof-$source.json" "$run/proof-$source.replay.json"
done
"$py" -B "$tool/replay_report.py" "$speech"/*/proof-references.json \
  $(for file in "$run"/proof-*.replay.json; do printf '%s\n' --replay "${file%.replay.json}.json" "$file"; done)
```

`replay_report.py` prints each engine over all sources and over each one. It counts a lowered capital under common words when the references write that word small inside a sentence at least 95% of the time, and under name-like words otherwise. The [spec](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md#dictation-heads) records the data, the cut-offs and the outcomes.

## Fast dev loop

Pack dev once, then score any teacher or student checkpoint in seconds. Proxy runs train on a seeded subset of shards, ten by default.

```sh
"$py" -B "$tool/dev_inputs.py"
"$py" -B "$tool/fast_dev.py" teacher "$run"/teacher-{1,2,3,4,5}.npz
"$py" -B "$tool/fast_dev.py" student "$run/student.npz" --json "$run/student.fast.json"
"$py" -B "$tool/proxy.py" teacher "$run/proxy-teacher.npz" --count 10 --offset 0 --score
```

`dev_inputs.py` writes `dev-packed.npz`, `.pkl` and the cached teacher states in `.npy`, with a verdict for every possible non-keep edit. `fast_dev.py` prints AP and the bar for each provider and fix. `--json` saves the full metrics. `proxy.py` writes the checkpoint to its output path and, with `--score`, the metrics beside it as `.fast.json`. `--init` starts from a checkpoint instead of fresh weights, `--peak` overrides the default peak and `--epochs` repeats the plan. `--manifest` takes a `shards.json`-style file instead of the pinned manifest. Each `--extra` file is a JSON list of shard entries. An entry can add `dir` for its `.npz`, `soft_dir` for its soft targets and `repeat` for passes per epoch. Teacher runs read frozen states from `<dir>/<sha256>.npy`. `mmbert.cache` writes them for an `.npz` in `$run`, for example `PYTHONPATH="$tool" "$py" -B -c "import mlx.core as mx, mmbert; w = {k: v.astype(mx.float16) for k, v in mmbert.weights().items()}; mmbert.cache(w, {'sha256': 'real-c0'})"`. The [spec](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md#english-model-v2) defines the verdicts and the bar.

## Real engine transcripts

Download VoxPopuli English training shards 3–29 at the pinned revision into `$voxpopuli`. Build the [evaluation CLI](../KeyVoxEvalRunner/README.md) and locate the shipping models as described there.

```sh
speech="$work/engine-speech"
"$py" -m pip install pyarrow==26.0.1 soundfile==0.14.0
"$py" -B "$tool/engine_audio.py" "$speech" "$voxpopuli"/train-000{03..29}-of-00030.parquet
/tmp/keyvox-eval/release/KeyVoxEvalRunner "$speech/train.jsonl" "$speech/capture" \
  "$whisper/ggml-base.bin" "$parakeet" Tools/Models 2>"$speech/capture.log"
"$py" -B "$tool/real_rows.py" "$speech/references.jsonl" "$run/real" "$speech/capture" --no-boundary
```

`engine_audio.py` keeps gold-flagged 4–30 second segments at 16 kHz mono and skips unknown speakers and every `ep:` speaker in the candidate manifest. It ranks each shard's candidates by SHA-256 of `v2/<audio_id>` and keeps the first `--limit` (default 4,000). It writes `wav/`, `train.jsonl` with split `train` and `references.jsonl`. `real_rows.py` writes `real.jsonl`, the packed `real.npz` and a one-entry `real.entry.json`. `--no-boundary` omits boundary labels and `--providers` limits the engines.

## English model v2

Keep the v1 checkpoints as `teacher-shipped.npz` and `student-shipped.npz`. Copy `real.entry.json` to `real-30.json` and `real-20.json` and add `"repeat": 30` or `"repeat": 20`. Write `v2-shards.json` from the pinned `shards.json` with `soft_dir` on every entry, and add the same `soft_dir` to `real-20.json`. Cache the real rows' teacher states first. `targets` refuses to write through a symlink.

```sh
"$py" -B "$tool/proxy.py" teacher "$run/teacher-v2.npz" --count 101 --extra "$run/real-30.json" \
  --init "$run/teacher-shipped.npz" --peak 0.0002 --score
"$py" -B "$tool/proxy.py" targets "$run/targets-v2" --manifest "$run/v2-shards.json" --count 101 \
  --extra "$run/real-20.json" --init "$run/teacher-v2.npz"
"$py" -B "$tool/proxy.py" student "$run/student.npz" --manifest "$run/v2-shards.json" --count 101 \
  --extra "$run/real-20.json" --init "$run/student-shipped.npz" --peak 0.00003 --score
```

`targets` ignores its output argument and writes `<sha256>.soft.npz` for every selected shard. Then fit the [dictation heads](#dictation-heads) on the new student.
