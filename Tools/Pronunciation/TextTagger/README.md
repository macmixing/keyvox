# English sound-alike build

This target writes only the generated English table and its configuration to [Tools/Models/text-tagger](../../Models/text-tagger). The [spec](../../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md) describes the measurements and the [source credits](LICENSES.md) cover build inputs.

## Rebuild

Use Apple Silicon macOS with Xcode, Homebrew Python 3.15 for Zstandard archives, and the [evaluation environment](../../KeyVoxEvalRunner/README.md) for Python 3.13 with PyObjC Cocoa and PyArrow. Run from the repository root. Use the complete frozen panel directory containing `dev.jsonl`, `test.jsonl` and `errors.json`. The build checks identity independently of row order and local recording paths. It reads no recordings.

Stage the typing models’ English Tatoeba snapshot built by [rewind_tatoeba.py](../../KeyVoxTypingModels/rewind_tatoeba.py). Its uncompressed hash must match [the source lock](sources.lock.json). The live export changes. The remaining sources download on demand or can be staged under their lock IDs. The WildChat directory holds the individual Parquet shards, about 15 GB total. All hashes are checked before use.

```sh
work=ModelTraining/artifacts/text-tagger
mkdir -p "$work/english/sources"
cp "$typing_data/sources/tatoeba/eng_sentences_at_cutoff.tsv.bz2" "$work/english/sources/tatoeba"
PATH="$work/env/bin:$PATH" Tools/Pronunciation/TextTagger/build.sh "$work/random"
"$work/env/bin/python" -m unittest discover -s Tools/Pronunciation/TextTagger
Tools/Pronunciation/verify_licenses.sh
```

The toolchain is built under `english/fst`. The tagger mode of `train_g2p.sh` trains Phonetisaurus with OpenGrm on the filtered multi-pronunciation TSV. It requires complete predictions for the remaining SCOWL spellings. The legacy signature fallback is unavailable in this mode.

The ignored `english/` directory holds the reusable `windows.jsonl` (source, document ID, cased text). `pronunciations.py` supplements the base dictionary from those windows with the saved Phonetisaurus model. It writes `supplement.tsv` and `counts.json`. The native batch index uses Xcode’s C++17 toolchain to retrieve possible matches. Python verifies pronunciation distance and learned classes, then ranks cased replacements.

### Measurement

`generate.py` takes the panel directory and writes the table and hash. It does not score the held-out half. The build runs `diagnose.py` on the fitting half only. The local report records a cause and pronunciation assessment for every error. `audit.tsv` lists the most frequent 50 word and 50 phrase rows.

To reproduce the comparison, preserve the previous build’s `lexicon.tsv`, `oov.txt`, `windows.jsonl` and `counts.json` under a separate directory before rebuilding. The original run used the inputs at commit `5ead8bf3`. With the candidate table frozen, run `diagnose.py <panel> --final-with-baseline <previous-directory>` once. It scores complete sequences, compares eligibility and saves the per-error report locally. Audit-only pronunciations never enter the table.
