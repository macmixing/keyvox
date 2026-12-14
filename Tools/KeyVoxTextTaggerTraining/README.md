# English dictation training data

Run on macOS from the checkout root. To reproduce the pinned Phase 5 shards, run the data generation commands at revision `f5797043`. Use the current training and evaluation tools with those shards. A fresh build at the current revision preserves boundary and casing pairings and writes a different manifest. The [spec](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md#calibration-and-replay) records both distributions.

Use the [Phase 2 build](../Pronunciation/TextTagger/README.md), including its local `english/build.json`, pronunciation inputs, exclusion sources and `windows.jsonl`. The [input manifest](../../ModelTraining/datasets/text-tagger/english.json) pins the source lock, windows and saved Phase 1 error files. Keep `random/{dev,test}.jsonl` alongside them. Only text and metadata are read.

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

- `inventory.py` checks the frozen references, indexes window byte offsets by length and counts heard and intended spans in the pinned text. Rebuild it if the table or corpus changes.
- `tokenizer.py` writes the local SentencePiece model and [runtime vocabulary](../Models/text-tagger/tokenizer.bin). The binary starts with ASCII `KVU1` and a little-endian UInt32 count. Each ID in order has a one-byte SentencePiece type, one-byte UTF-8 length, little-endian Float32 score and piece bytes. Use identity normalization, a dummy leading space, escaped spaces, preserved whitespace and byte fallback. There are no BOS or EOS IDs.
- `corpus_counts.py` learns frequency, casing and clause statistics from the full clean pool. `select_text.py` resegments within source windows at sentence breaks, samples lengths using dev aggregates, checks exclusions again and writes `dictation.jsonl`. The [selection](../../ModelTraining/datasets/text-tagger/selection.json) pins this input and its offset index.
- [Context weights](../../ModelTraining/datasets/text-tagger/contexts.json) apply capped, smoothed log ratios to eligible corruptions. To recalibrate, use `profile_contexts.py --manifest <original-shards.json> before-contexts.json` on the original Phase 3 shards, then `profile_contexts.py --teacher <original-teacher.predictions.json> dev-contexts.json` and `context_weights.py` with the model environment below. Only aggregate feature counts enter the ratios. Reproduction uses the committed weights directly.
- `build.py` uses [corruption.json](../../ModelTraining/datasets/text-tagger/corruption.json) to allocate dev error combinations across the shuffled selection. Random dev supplies the joint fix counts and the shares of pairs missing from targeted dev. Only substitute a targeted boundary with the same casing requirement. Targeted counts divide the remaining substitutions. The [report](../../ModelTraining/datasets/text-tagger/calibration.json) records dev and measured training counts. Joint keys are boundary, casing and sound counts per affected window, in that order.
- Rebuild the data stages for a new corpus. Keep generated JSONL, inventories and the SentencePiece model local. Track the manifests and runtime table.

## Reading the training set

Read both lists in [shards.json](../../ModelTraining/datasets/text-tagger/shards.json) and mix their rows when training. `base` covers every source offset once. `additional` contains distinct variants for word-count pairs with fewer eligible windows than required. The manifest pins compressed byte lengths, SHA-256 digests, rows and clean and heard word totals. Each local file is `$work/shards/<sha256>.jsonl.gz`. Use `shards.read(entry)` to check its bytes and stream the rows. Only the files named by this manifest belong to the current build.

The build checks the pinned inventory and references, then indexes eligible sites using the corruption rules. When two rows have the same inline input, preserve the clean row and redraw the conflicting edit. If the original has no alternative, transfer the full edit combination to a clean window. The final pass reopens the shards and checks hashes, coverage of every original offset, unique inline inputs, both replays, reference overlap and the emitted label mix against both the allocation and the original raw random templates before publishing the manifest.

## Reading a training row

`offset` locates the original JSON line in the selected `dictation.jsonl` by byte. Feed only the corrupted inline `text` to the encoder. All indices address zero-based Phase 2 words in that string. `seams` lists the first word after each paragraph break for measurement and replay. `boundary` stores word/action pairs. `casing` is dense with null for masked words. `sound` stores half-open start, stop and exact cased target triples. `keep_original` stores every eligible unchanged heard range, including overlapping matches. Mixed-case spellings receive keep labels. Resolve candidate lists against the pinned table. Replay all positive edits right to left on both inline and reconstructed paragraph text, preserving bytes outside the edits.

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
"$py" -B "$tool/coverage.py"
"$py" -B "$tool/sound_weights.py"
"$py" -B "$tool/mmbert.py"
"$py" -B "$tool/fit.py" teacher
"$py" -B "$tool/select_epoch.py" teacher
"$py" -B "$tool/validation.py"
"$py" -B "$tool/sound_ranking.py" "$run/teacher.npz"
"$py" -B "$tool/fit.py" targets
"$py" -B "$tool/fit.py" student
"$py" -B "$tool/select_epoch.py" student
"$py" -B -m unittest discover -s "$tool" -p distillation_test.py
```

`coverage.py` counts eligible dev substitutions with matching positive synthetic labels. `sound_weights.py` balances the positive loss using aggregate histograms of the eligible alternatives. Rebuild these weights with the shards. `validation.py` corrupts unused clean source documents. `sound_ranking.py` diagnoses keep decisions and alternative ranks on those substitutions and dev. Only the dev curves select checkpoints.

`examples.py` checks both tokenizers, teacher weights, input lineage and shard digests. It aligns word endpoints independently for each encoder. `mmbert.py` compares against Transformers, then caches the frozen trunk by shard digest. Only reuse these caches for the same input pins and encoder. Teacher and student runs checkpoint after each shard. With unchanged inputs and settings, use `--resume` and the same `--epoch` to restart a pass. Selection continues from the current best optimizer state while mean average precision over six dev series improves. Keep the best complete epoch. Generate its targets before distillation. The [spec](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md) describes the objective and numerical comparison.

## Dev calibration and replay

Keep the verified dev captures in `random/capture/`. The following commands use only recorded dev text and reject other splits. Set `DEVELOPER_DIR` to Xcode’s Developer directory. Use a fresh scratch directory for the Mac executable.

```sh
exporter=Tools/KeyVoxTextTaggerRuntime/export.py
"$py" -B "$tool/dev.py"
"$py" -B "$exporter" "$work/runtime" --checkpoint "$run/student.npz"
"$py" -B "$tool/tune.py"
"$py" -B "$tool/curves.py" fp
"$py" -B "$tool/curves.py" w8
(cd Tools/KeyVoxEvalRunner && xcrun swift build -c release --product TaggerReplay --scratch-path /tmp/keyvox-replay)
"$py" -B "$tool/operating_point.py" --sweep /tmp/keyvox-replay/release/TaggerReplay
"$py" -B "$exporter" "$work/runtime" --checkpoint "$run/student.npz" --thresholds "$run/thresholds.json"
cp "$work/runtime/"{tagger-v1.kvdt,tagger_config.json,sound-alike-groups-en.kvs,tokenizer.bin} Tools/Models/text-tagger/
/tmp/keyvox-replay/release/TaggerReplay Tools/Models "$run/captures.json" "$run/replay.json"
"$py" -B "$tool/report.py"
```

`tune.py` requires the quantized reference to reproduce the exported bytes. It records paired FP32 and W8A32 deltas. `curves.py` scores each head independently against Phase 1 labels. `operating_point.py` searches strict 0.001 cutoffs for removal, comma and casing with sound-alikes disabled. Replay each distinct set of accepted edits once per capture through Swift, including leave-one-out comparisons. Require at least four full recoveries per harmful edit separately for each provider and fix. Both boundary actions share this limit. An active fix needs at least one recovery on each provider. Minimize the sum of the shared cutoffs and prefer more full recoveries on ties.

For unresolved edits, send the local `blind.json` pairs to three independent text reviewers. Ask which version is closer to the reference in meaning, case and punctuation, allowing equivalent forms. Save each token-to-verdict map (`A`, `B` or `equal`) as `vote-0.json` through `vote-2.json` in `$run/ballots/`. Use a new filename prefix for each batch. A split without a majority requires a new blind panel. Save those mappings with an `adjudicate-` filename prefix. Repeat calibration without `--sweep` to reuse the same model’s combinations. Pending votes initially contribute zero harms. Require all votes at the chosen point before publishing it. Keep all item-level evidence local.

`report.py` checks the final Swift decisions against W8A32, verifies the untouched baseline on edited clips and enforces the same harm ratio. Full casing repairs include verified recoveries caused by boundary edits when the ablated output still has the casing error.

## Fast dev loop

Pack dev once, then score any teacher or student checkpoint in seconds. Proxy runs train on a seeded subset of shards, ten by default.

```sh
"$py" -B "$tool/dev_inputs.py"
"$py" -B "$tool/fast_dev.py" teacher "$run"/teacher-{1,2,3,4,5}.npz
"$py" -B "$tool/fast_dev.py" student "$run/student.npz" --json "$run/student.fast.json"
"$py" -B "$tool/proxy.py" teacher "$run/proxy-teacher.npz" --count 10 --offset 0 --score
```

`dev_inputs.py` writes `dev-packed.npz`, `.pkl` and the cached teacher states in `.npy`, with a verdict for every possible non-keep edit. `fast_dev.py` prints AP and the bar for each provider and fix. `--json` saves the full metrics. `proxy.py` writes the checkpoint to its output path and, with `--score`, the metrics beside it as `.fast.json`. `--init` starts from a checkpoint instead of fresh weights, `--peak` overrides the default peak, `--epochs` repeats the plan and `--unweighted` disables the sound loss weights. `--manifest` takes a `shards.json`-style file instead of the pinned manifest. Each `--extra` file is a JSON list of shard entries. An entry can add `dir` for its `.npz`, `soft_dir` for its soft targets and `repeat` for passes per epoch. Teacher runs read frozen states from `<dir>/<sha256>.npy`. `mmbert.cache` writes them for an `.npz` in `$run`, for example `PYTHONPATH="$tool" "$py" -B -c "import mlx.core as mx, mmbert; w = {k: v.astype(mx.float16) for k, v in mmbert.weights().items()}; mmbert.cache(w, {'sha256': 'real-c0'})"`. The [spec](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md#english-model-v2) defines the verdicts and the bar.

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

`engine_audio.py` keeps gold-flagged 4–30 second segments at 16 kHz mono and skips unknown speakers and every `ep:` speaker in the candidate manifest. It ranks each shard's candidates by SHA-256 of `v2/<audio_id>` and keeps the first `--limit` (default 4,000). It writes `wav/`, `train.jsonl` with split `train` and `references.jsonl`. `real_rows.py` writes `real.jsonl`, the packed `real.npz` and a one-entry `real.entry.json`. `--no-boundary` omits boundary labels, `--sound-only` keeps only sound-alike and `keep_original` labels and `--providers` limits the engines.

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

`targets` ignores its output argument and writes `<sha256>.soft.npz` for every selected shard. Then repeat dev calibration and replay above. `tune.py` reads `$run/student.npz`.
