# English dictation training data

Run on macOS from the checkout root. Use the [Phase 2 build](../Pronunciation/TextTagger/README.md), including its local `english/build.json`, pronunciation inputs, exclusion sources and `windows.jsonl`. The [input manifest](../../ModelTraining/datasets/text-tagger/english.json) pins the source lock, windows and saved Phase 1 error files. Keep `random/{dev,test}.jsonl` alongside them. Only text and metadata are read.

```sh
tool=Tools/KeyVoxTextTaggerTraining
work=ModelTraining/artifacts/text-tagger/training
python3.13 -m venv "$work/venv"
py="$work/venv/bin/python"
"$py" -m pip install -r "$tool/requirements.txt"
"$py" -B "$tool/inventory.py"
"$py" -B "$tool/tokenizer.py"
"$py" -B "$tool/build.py"
"$py" -B -m unittest discover -s "$tool"
```

- `inventory.py` checks the frozen references, indexes window byte offsets by length and scarce word-count pair, and counts heard spans in the pinned text. Rebuild it if the table or corpus changes.
- `tokenizer.py` writes the local SentencePiece model and [runtime vocabulary](../Models/text-tagger/tokenizer.bin). The binary starts with ASCII `KVU1` and a little-endian UInt32 count. Each ID in order has a one-byte SentencePiece type, one-byte UTF-8 length, little-endian Float32 score and piece bytes. Use identity normalization, a dummy leading space, escaped spaces, preserved whitespace and byte fallback. There are no BOS or EOS IDs.
- `build.py` uses [corruption.json](../../ModelTraining/datasets/text-tagger/corruption.json) to produce `training.jsonl`. Random dev sets the error rates and the share of sound pairs missing from targeted dev. Targeted counts divide the remaining substitutions. The separate `expanded.jsonl` and `random.jsonl` replay dev distributions on synthetic text for calibration checks only. The [report](../../ModelTraining/datasets/text-tagger/calibration.json) records hashes and measured counts. Joint keys are boundary, casing and sound counts per affected window, in that order.
- Rebuild all three stages for a new corpus. Keep generated JSONL, inventories and the SentencePiece model local. Track the manifests and runtime table.

## Reading a training row

`offset` locates the original JSON line in the pinned windows file by byte. Feed only the corrupted inline `text` to the encoder. All indices address zero-based Phase 2 words in that string. `seams` lists the first word after each paragraph break for measurement and replay. `boundary` stores word/action pairs. `casing` is dense with null for masked words. `sound` stores half-open start, stop and exact cased target triples. `keep_original` stores every eligible unchanged heard range, including overlapping matches. Mixed-case spellings receive keep labels. Resolve candidate lists against the pinned table. Replay all positive edits right to left on both inline and reconstructed paragraph text, preserving bytes outside the edits.

See the [spec](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md#english-training-data) for source exclusions, sampling and measured results.
