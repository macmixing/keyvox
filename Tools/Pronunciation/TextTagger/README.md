# English text tagger corpus build

This target writes the clean English windows that every [training stage](../../KeyVoxTextTaggerTraining/README.md) reads. It also supplies the pinned CMUdict that the [runtime exporter](../../KeyVoxTextTaggerRuntime/README.md) reads for the list of spellings with an edge apostrophe. The [spec](../../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md) describes the measurements and the [source credits](LICENSES.md) cover build inputs.

## Rebuild

Use Apple Silicon macOS with Xcode and the [evaluation environment](../../KeyVoxEvalRunner/README.md) for Python 3.13 with PyObjC Cocoa and PyArrow. Run from the repository root. Use the complete frozen panel directory containing `dev.jsonl`, `test.jsonl` and `errors.json`. The build checks identity independently of row order and local recording paths. It reads no recordings.

The build downloads the [locked sources](sources.lock.json) or reuses files under their lock IDs. Preserve the full English Tatoeba export in `english/sources/tatoeba-full` as a bzip2 archive. The upstream URL rolls forward, so subsequent builds need the saved snapshot with the pinned uncompressed SHA-256. WildChat uses all 86 Parquet shards. The build verifies the hashes before use.

```sh
work=ModelTraining/artifacts/text-tagger
PATH="$work/env/bin:$PATH" Tools/Pronunciation/TextTagger/build.sh "$work/random"
"$work/env/bin/python" -m unittest discover -s Tools/Pronunciation/TextTagger
Tools/Pronunciation/verify_licenses.sh
```

The ignored `english/` directory holds the reusable `windows.jsonl` (source, document ID, cased text). All three Libriheavy training manifests contribute original book text to a common pool. The build caps books at 15% of accepted words. Windows that overlap a panel reference are left out.

`lexicon.py` reads the pinned CMUdict spellings. `phrases.py` splits text into words and keeps an apostrophe at a word's edge only when CMUdict spells the word that way and the apostrophe is not one of a pair of quotes.
