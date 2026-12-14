# English sound-alike build

This target writes only the generated English table and its configuration to [the build dataset](../../../ModelTraining/datasets/text-tagger). The [spec](../../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md) describes the measurements and the [source credits](LICENSES.md) cover build inputs.

## Rebuild

Use Apple Silicon macOS with Xcode, Homebrew Python 3.15 for Zstandard archives, and the [evaluation environment](../../KeyVoxEvalRunner/README.md) for Python 3.13 with PyObjC Cocoa and PyArrow. Run from the repository root. Use the complete frozen panel directory containing `dev.jsonl`, `test.jsonl` and `errors.json`. The build checks identity independently of row order and local recording paths. It reads no recordings.

The build downloads the [locked sources](sources.lock.json) or reuses files under their lock IDs. Preserve the full English Tatoeba export in `english/sources/tatoeba-full` as a bzip2 archive. The upstream URL rolls forward, so subsequent builds need the saved snapshot with the pinned uncompressed SHA-256. WildChat uses all 86 Parquet shards. The build verifies the hashes before use.

```sh
work=ModelTraining/artifacts/text-tagger
PATH="$work/env/bin:$PATH" Tools/Pronunciation/TextTagger/build.sh "$work/random"
"$work/env/bin/python" -m unittest discover -s Tools/Pronunciation/TextTagger
Tools/Pronunciation/verify_licenses.sh
```

The toolchain is built under `english/fst`. The tagger mode of `train_g2p.sh` trains Phonetisaurus with OpenGrm on the filtered multi-pronunciation TSV. It requires complete predictions for the remaining SCOWL spellings. The legacy signature fallback is unavailable in this mode.

The ignored `english/` directory holds the reusable `windows.jsonl` (source, document ID, cased text). All three Libriheavy training manifests contribute original book text to a common pool. The build caps books at 15% of accepted words. `pronunciations.py` predicts missing English spellings from the windows and writes `supplement.tsv`. The C++17 index counts repeated prefixes of word suffixes, then intersects their pronunciation paths with fitting rules. Python checks the full phone changes, ranks the alternatives and writes at most eight per heard sequence.

### Measurement

`generate.py` takes the panel directory and writes the table and hash. The build runs `diagnose.py` on the fitting half only. The local report records a cause and pronunciation assessment for every error. `audit.tsv` lists the most frequent 50 word and 50 phrase rows.

The build decodes the [block format](table.py) and checks every sequence and rank against the complete output before publication. The readable `ranked.tsv` stays local. The verifier checks the training table schema, hash, references and alternative limit. A local `build.json` binds that table to the rankings, model, text and pronunciation inputs. Diagnosis checks these hashes before and after measurement. The [runtime exporter](../../KeyVoxTextTaggerRuntime/README.md) indexes the verified records for memory-mapped lookup.

After freezing a new table, run `python Tools/Pronunciation/TextTagger/diagnose.py <panel> --final` once. It scores complete sequences from the decoded file and exclusively creates the per-error `held-<table-sha256>.json` under `english/`. The same table cannot overwrite that report. Fitting diagnostics remain repeatable. Panel spellings never supply corpus counts.
