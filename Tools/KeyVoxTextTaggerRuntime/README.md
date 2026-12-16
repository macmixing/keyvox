# Dictation tagger verification

Use the pinned [English builds](../KeyVoxTextTaggerTraining/README.md) on Apple silicon with Python 3.13 and Xcode. The exporter uses the local SentencePiece model, clean windows and pinned CMUdict. Run from the checkout root.

```sh
work=ModelTraining/artifacts/text-tagger
tool=Tools/KeyVoxTextTaggerRuntime
python3.13 -m venv "$work/runtime-env"
py="$work/runtime-env/bin/python"
"$py" -m pip install -r "$tool/requirements.txt"
"$py" -B "$tool/export.py" "$work/runtime"
```

The exporter verifies the tokenizer and writes `apostrophes-en.txt`, the CMUdict spellings that begin or end with an apostrophe. Supply `--checkpoint "$work/phase5/student.npz" --head "$work/phase5/dictation-heads.npz" --thresholds "$work/phase5/thresholds.json"` for the trained English export, with the two heads and cut-offs from [dictation_heads.py](../KeyVoxTextTaggerTraining/README.md#dictation-heads). Without these options the exporter uses deterministic random weights and neutral cut-offs. Both paths write reference scores for every sentence period and stray-capital candidate, isolated matrix inputs and products. The first qualifying clean window has 40 words, 60 subwords and a terminal boundary. Only the local verification folder contains its text. No recordings are needed.

Run from `Packages/KeyVoxTextTagger` with the generated directory in place. Otherwise the PyTorch-dependent cases skip. Choose an installed arm64 Simulator and use fresh temporary build directories.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift test -c release --scratch-path /tmp/keyvox-tagger-mac
xcodebuild test -scheme KeyVoxTextTagger -configuration Release \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -derivedDataPath /tmp/keyvox-tagger-sim ENABLE_TESTABILITY=YES -enableCodeCoverage NO -parallel-testing-enabled NO
```

Check the `TAGGER` lines. Projection maxima are in Accelerate, tiled ARM64 and scalar order. Attention covers both matrix orientations. Forward comparisons include all logits and probabilities for the short sample, multiple windows and an oversized word. Memory sampling starts before load and includes five short calls, three overlapping-window calls and a 4,800-word call. Latency covers 100 warm calls with no sampler active. Every measured call also identifies the language of its text, as Core does for an engine that reports none. Delete the temporary build directories after recording results.

After both pass, run the [physical AU procedure](Device/README.md) with the same directory. Android uses the [EngineBridge cross-build](../../Android/README.md#engine-build) only. See the [runtime package](../../Packages/KeyVoxTextTagger/README.md) for binary formats.
