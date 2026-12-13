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

The ignored `english/` directory holds the reusable `windows.jsonl` (source, document ID, cased text). The Libriheavy input is a text manifest. Use only original book words and limit their share to 15% of accepted words. `pronunciations.py` predicts missing English spellings from those windows before counting repeated sequences. It writes `supplement.tsv` and `counts.json`. The native batch index uses Xcode’s C++17 toolchain to retrieve possible matches. Python verifies pronunciation distance and learned classes, then ranks cased replacements.

### Measurement

`generate.py` takes the panel directory and writes the table and hash. It does not score the held-out half. The build runs `diagnose.py` on the fitting half only. The local report records a cause and pronunciation assessment for every error. `audit.tsv` lists the most frequent 50 word and 50 phrase rows.

The build keeps the top eight alternatives per span in local `ranked.tsv` before applying the 500,000-byte limit to the shipped TSV. The verifier checks both its size and hash. A local `build.json` binds that table to the saved rankings, model, counts, text and pronunciation inputs. Diagnosis checks these hashes before and after measurement.

To reproduce the comparison, preserve the previous build’s `lexicon.tsv`, `supplement.tsv`, `oov.txt`, `windows.jsonl` and `counts.json` under a separate directory before rebuilding. The previous run used the inputs at commit `6bab8298`. With the candidate table frozen, run `python Tools/Pronunciation/TextTagger/diagnose.py <panel> --final-with-baseline <previous-directory>` once. It scores complete sequences, compares eligibility and exclusively creates the per-error `held-<table-sha256>.json` under `english/`. The same table cannot overwrite that report. Fitting diagnostics remain repeatable. Panel spellings never supply corpus counts.
