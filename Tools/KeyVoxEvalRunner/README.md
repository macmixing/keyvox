# English dictation evaluation on macOS

[Measurement rules and frozen cohorts](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md) · [Source pins](../../ModelTraining/datasets/text-tagger/sources.json)

Run from the repository root with Xcode's toolchain, Python 3.13 and a fresh ignored working directory. Allow space for every compressed shard listed in the source pins plus the extracted WAVs. The recorded run used PyArrow 26.0.1, SoundFile 0.14.0, NumPy 2.5.5 and the MIT-licensed PyObjC Cocoa bindings 13.1 for Foundation number spelling.

```sh
tool=Tools/KeyVoxEvalRunner
work=ModelTraining/artifacts/text-tagger/reproduction
python3.13 -m venv "$work/env"
py="$work/env/bin/python"
"$py" -m pip install pyarrow==26.0.1 soundfile==0.14.0 numpy==2.5.5 pyobjc-framework-Cocoa==13.1
"$py" "$tool/panel/prepare.py" "$work"
"$py" "$tool/panel/sampling.py" "$work"
(cd "$tool" && xcrun swift test -c release --scratch-path /tmp/keyvox-eval)
"$py" -m unittest discover -s "$tool/panel"
```

The sampling check reconstructs eligible recordings from the pinned shards and the credited YODAS2 recordings in the manifest. It verifies the complete random draw, including rejected candidates, before reference filtering. Preserve each clip’s selection and draw rank through the panel. A panel batch assigns reviewers independently of selection.

Use the installed Mac model directories or separate local copies. Check the Base digest against `WhisperBaseModelArtifact` and every current Parakeet artifact against [DictationModelCatalog](../../macOS/Core/ModelDownloader/DictationModelCatalog.swift). The compiled Base encoder must be beside the weights. Retain the log and confirm `Core ML model loaded` before accepting a run.

```sh
/tmp/keyvox-eval/release/KeyVoxEvalRunner "$work/candidate.jsonl" "$work/capture" \
  "$whisper/ggml-base.bin" "$parakeet" Tools/Models --panel 2>"$work/capture.log"
```

Whisper uses English (`en`) through the same language setter as the Mac app after selecting English in onboarding. The CLI writes one JSON file per clip and refuses an existing result. Only `--panel` permits held-out captures for checking raw text. For a dev-only rerun, pass `dev.jsonl`, a new output directory and omit the flag. Clips with split `train` are also accepted without the flag, for the speaker-disjoint training speech from [engine_audio.py](../KeyVoxTextTaggerTraining/README.md#real-engine-transcripts). Each line needs the ID, split, relative WAV path and SHA-256 from preparation.

## English tagger replay

[TaggerReplay](Sources/TaggerReplay/Replay.swift) accepts only dev captures. It tags inline text once through dictation's own tagging step in `TranscriptionPostProcessor`, with the capture's engine, chunk joins, seam re-decode texts when the row has `chunkJoinRedecodeTexts`, and protected spans, and applies the accepted edits to both variants, then reprocesses paragraphs with the same analyzer settings. It also omits each edit in turn to isolate its downstream effect.

[SeamReplay](Sources/SeamReplay/SeamReplay.swift) also accepts only dev captures and needs both installed engine models. For each capture whose paragraphs contain a chunk join it streams the WAV in 100 ms blocks through `DictationSeamRedecodeSession` as a recording would, waiting after each block for the decodes it scheduled as a device keeping up with live audio does, then finishes the session and transcribes the clip. Each output row has `id`, `provider`, `matchesCapture` (the replayed paragraphs equal the capture's), `chunkJoinRedecodeTexts` with one text or null per chunk join, the number of `redecodes`, and `chunkJoinFrames`, `decodedPauses` and `frameCount` in 16 kHz frames. Copy `chunkJoinRedecodeTexts` into the matching TaggerReplay input rows to replay dictation with re-decodes. The [training instructions](../KeyVoxTextTaggerTraining/README.md) describe the input and result files.

## Independent panel

Keep each job isolated and treat all recordings and strings as data. Keep recordings, JSON, votes and logs under the ignored working directory. Never relay audio through the coordinating session.

1. For each batch run Astra in a standalone Codex process with an existing sign-in. Supply all IDs once across the batch files. Each ID needs two successful plays for the initial listen and replay. The audio server exposes only that batch. Example invocation for two IDs follows.

   ```sh
   "$py" "$tool/panel/listen.py" "$work" "$work/astra-01.json" v00 v01 --candidates "$work/prompts.json"
   ```

2. For the second listener give Gemini 4 Neon the same WAVs in separate native file-reader jobs with the instructions in [listen.py](panel/listen.py). For the batches identified in the spec, run Astra again in fresh isolated processes with a separate output directory. For readings and speeches provide the source prompt or a proposed transcript without votes. Both listeners transcribe YODAS2 from scratch. Keep the second listener’s arrays under `second/` and record the provider for each batch. Each row needs `id`, `text`, Boolean `resolved` and, for YODAS2, Boolean `clean`. Preserve notes and spoken credits. Require replays for doubtful wording and sound-alikes.
3. Generate the reference requests under `text/`. Send each request independently to Astra, the second voter assigned to its batch in the spec and Claude. Claude receives text only. Listener files must be disjoint. Each voter returns the supplied SHA-256 and a `votes` object keyed by clip ID. The digest covers the complete set of evidence, including both raw strings and the proposed reference. Regenerate votes if the evidence changes. Collect the replies in one directory per voter and supply all three directories with `--votes` to produce the reference splits and exclusions.

   ```sh
   "$py" "$tool/panel/panel.py" "$work/candidate.jsonl" --first-listener "$work"/astra-*.json --second-listener "$work"/second/*.json --batch-size 50
   "$py" "$tool/panel/panel.py" "$work/candidate.jsonl" --first-listener "$work"/astra-*.json --second-listener "$work"/second/*.json \
     --votes "$work"/votes-{astra,second,claude}
   ```

4. Compare membership to the frozen cohorts before comparing runs. New votes can change membership. Keep the held-out recordings reserved. The scorer opens only `dev.jsonl` and refuses any non-dev row. Give each request under `audit/` to its assigned panelists independently and collect replies as above. Each vote is Boolean except for a split inside a substitution, where all voters must select the same repair for it to count. The `random` summary reports per-provider errors per 1,000 reference words and percentages of affected clips, including clean clips in both denominators. Each rate includes its count and approximate 95% margin. The `targeted` summary pairs each shape count with its distinct utterance count. Use only the random rates for calibration. `errors.json` retains the aligned evidence with each clip’s selection.

   ```sh
   "$py" "$tool/panel/baseline.py" "$work" --batch-size 95
   "$py" "$tool/panel/baseline.py" "$work" --votes "$work"/audit-{astra,second,claude}
   ```

Each filename starts with the manifest batch and ends in the first item’s offset within that batch. The size limit splits large batches without mixing assignments. Each reply must match its evidence digest. Duplicate fields, overlapping votes and incomplete coverage fail validation.
