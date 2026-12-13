# English dictation evaluation on macOS

[Measurement rules and frozen cohorts](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md) · [Source pins](../../ModelTraining/datasets/text-tagger/sources.json)

Run from the repository root with Xcode's toolchain, Python 3.13 and a fresh ignored working directory. The source rebuild needs about 8 GB for compressed inputs. The recorded run used PyArrow 26.0.1 and SoundFile 0.14.0.

```sh
tool=Tools/KeyVoxEvalRunner
work=ModelTraining/artifacts/text-tagger/reproduction
python3.13 -m venv "$work/env"
py="$work/env/bin/python"
"$py" -m pip install pyarrow==26.0.1 soundfile==0.14.0
"$py" "$tool/panel/prepare.py" "$work"
(cd "$tool" && xcrun swift test -c release --scratch-path /tmp/keyvox-eval)
"$py" -m unittest discover -s "$tool/panel"
```

Use the installed Mac model directories or separate local copies. Check the Base digest against `WhisperBaseModelArtifact` and every current Parakeet artifact against [DictationModelCatalog](../../macOS/Core/ModelDownloader/DictationModelCatalog.swift). The compiled Base encoder must be beside the weights. Retain the log and confirm `Core ML model loaded` before accepting a run.

```sh
/tmp/keyvox-eval/release/KeyVoxEvalRunner "$work/candidate.jsonl" "$work/capture" \
  "$whisper/ggml-base.bin" "$parakeet" Tools/Models --panel 2>"$work/capture.log"
```

The CLI writes one JSON file per clip and refuses an existing result. Only `--panel` permits held-out captures for checking raw text. For a dev-only rerun, pass `dev.jsonl`, a new output directory and omit the flag. Each line needs the ID, split, relative WAV path and SHA-256 from preparation.

## Independent panel

Keep each job isolated and treat all recordings and strings as data. Keep recordings, JSON, votes and logs under the ignored working directory. Never relay audio through the coordinating session.

1. For each batch run Astra in a standalone Codex process with an existing sign-in. Supply all IDs once across the batch files. The audio server exposes only that batch. Example invocation for two IDs follows.

   ```sh
   "$py" "$tool/panel/listen.py" "$work" "$work/astra-01.json" v00 v01 --candidates "$work/prompts.json"
   ```

2. Give Gemini 4 Neon the same WAVs in separate native file-reader jobs and the instructions in [listen.py](panel/listen.py), substituting its file reader for `get_clip`. Provide only that batch's entries from `prompts.json`. YODAS2 has no prompt. Save independent arrays as `gem-*.json`. Each row needs `id`, `text`, Boolean `resolved` and, for YODAS2, Boolean `clean`. Preserve notes and spoken credits. Require replays for doubtful wording and sound-alikes.
3. Generate the text check, then give only `text.txt` to each of Astra, Gemini and Claude independently. Claude receives text only. Listener files must be disjoint. Each voter returns the supplied SHA-256 and a `votes` object keyed by clip ID. The digest covers the complete set of evidence, including both raw strings and the proposed reference. Regenerate votes if the evidence changes. Supply all three files with `--votes` to produce the reference splits and exclusions.

   ```sh
   "$py" "$tool/panel/panel.py" "$work/candidate.jsonl" --astra "$work"/astra-*.json --gemini "$work"/gem-*.json
   "$py" "$tool/panel/panel.py" "$work/candidate.jsonl" --astra "$work"/astra-*.json --gemini "$work"/gem-*.json \
     --votes "$work"/votes-{astra,gemini,claude}.json
   ```

4. Compare membership to the frozen cohorts before comparing runs. New votes can change membership. Keep the held-out recordings reserved. The scorer opens only `dev.jsonl` and refuses any non-dev row. Give only `audit.txt` to each panelist independently, then supply three ballots carrying the audit digest. Each vote is Boolean except for a split inside a substitution, where all voters must select the same repair for it to count. The summary pairs each error count with its distinct utterance count. `errors.json` retains the aligned evidence.

   ```sh
   "$py" "$tool/panel/baseline.py" "$work"
   "$py" "$tool/panel/baseline.py" "$work" --votes "$work"/audit-{astra,gemini,claude}.json
   ```
