# English sound-alike build

This target writes only the generated English table and its configuration to [Tools/Models/text-tagger](../../Models/text-tagger). The [spec](../../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md) describes the measurements and the [source credits](LICENSES.md) cover build inputs.

## Rebuild

Use Apple Silicon macOS with Xcode, Homebrew Python 3.15 for Zstandard archives, and the [evaluation environment](../../KeyVoxEvalRunner/README.md) for Python 3.13 with PyObjC Cocoa. Run from the repository root. Use the complete frozen panel directory containing `dev.jsonl`, `test.jsonl` and `errors.json`. The build checks identity independently of row order and local recording paths. It reads no recordings.

Stage the typing models’ English Tatoeba snapshot built by [rewind_tatoeba.py](../../KeyVoxTypingModels/rewind_tatoeba.py). Its uncompressed hash must match [the source lock](sources.lock.json). The live export changes. The remaining sources download on demand or can be staged under their lock IDs. All hashes are checked before use.

```sh
work=ModelTraining/artifacts/text-tagger
mkdir -p "$work/english/sources"
cp "$typing_data/sources/tatoeba/eng_sentences_at_cutoff.tsv.bz2" "$work/english/sources/tatoeba"
PATH="$work/env/bin:$PATH" Tools/Pronunciation/TextTagger/build.sh "$work/random"
"$work/env/bin/python" -m unittest discover -s Tools/Pronunciation/TextTagger
Tools/Pronunciation/verify_licenses.sh
```

The toolchain is built under `english/fst`. The tagger mode of `train_g2p.sh` trains Phonetisaurus with OpenGrm on the filtered multi-pronunciation TSV. It requires complete predictions for the remaining SCOWL spellings. The legacy signature fallback is unavailable in this mode.

The ignored `english/` directory also holds `lexicon.tsv` (stressed ARPAbet), `windows.jsonl` (source, document ID, cased text), `counts.json` (eligible cased spans) and `audit.tsv` (most frequent retained words and phrases). The filtered windows supply the clean training corpus. The generator reports complete candidate coverage from the serialized table. Run `generate.py` with the same panel directory to repeat grouping from unchanged windows, lexicon and generated-spelling inventory (`oov.txt`).
