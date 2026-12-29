# KeyVox Model Training

This folder contains the source-of-truth training materials for local model adapters.

## Tracked

- `datasets/`
  - JSONL training, validation, and held-out test data.
  - Large datasets are stored compressed. `tools/natural-rewrites/README.md` explains how to unpack them.
- `prompts/`
  - Runtime and training prompts used by adapter runs.
- `specs/`
  - Human-readable behavior specs.
- `runs/`
  - Reproducible run scripts, configs, manifests, and lineage docs.
- `tools/`
  - Data and training tools shared by several runs.

## Ignored

- `artifacts/`
  - Local adapter checkpoints, converted GGUF files, and training outputs.
  - `artifacts/current/` should only contain the promoted local artifact cache for the current adapter in each style.
  - Older promoted artifacts belong in `artifacts/archive/`; rejected experiments belong in `artifacts/rejected/` only when they are intentionally preserved for diagnosis.
- `models/`
  - Local base model files used for training or testing.

Tracked `datasets/` and `runs/` are the reproducible source of truth. Ignored artifacts are a local cache. The bundled runtime GGUF under `Packages/KeyVoxVibesAdapters` is the app-shipped adapter artifact and should be tracked.

## Current Polished Adapter

- Current run: `runs/polished/alpha-029`, trained from the base model
- Datasets: `datasets/polished/alpha-029-base` and `datasets/shared/dictated-messages`
- Shared tools: `tools/natural-rewrites`
- Runtime app resource: `Packages/KeyVoxVibesAdapters/Sources/KeyVoxVibesAdapters/Resources/Adapters/polished-alpha-029-lora.gguf`

## Before Promoting a Polished Adapter

The messages a new adapter is trained for do not show what it lost. Do both of these with the new adapter and the one the app has, and compare them:

- Run the opt-in live Polished tests in `Packages/KeyVoxLocalInference`. They need `KEYVOX_RUN_LOCAL_STYLE_TESTS=1`, `KEYVOX_LOCAL_MODEL_PATH` with the base GGUF file and `KEYVOX_LOCAL_ADAPTER_PATH` with the adapter. `KEYVOX_LIVE_STYLE_FILTER=polished` leaves out the other styles.
- Rewrite rows of `valid.jsonl` and `test.jsonl` of the earlier datasets in `datasets/polished`, and count the exact matches.

## Current Casual Adapter

- Current run: `runs/casual/casual-alpha-10`, trained from the base model
- Datasets: `datasets/casual/casual-alpha-10-base` and `datasets/shared/dictated-messages`
- Shared tools: `tools/natural-rewrites`
- Runtime app resource: `Packages/KeyVoxVibesAdapters/Sources/KeyVoxVibesAdapters/Resources/Adapters/casual-alpha-10-lora.gguf`

The earlier datasets of both styles stay in use. Each new dataset holds rows drawn from them.

## Polished Run Status

- Current: `runs/polished/alpha-029`
- Previously promoted: `runs/polished/alpha-017`, `runs/polished/alpha-019`, `runs/polished/alpha-020`, `runs/polished/alpha-021`, `runs/polished/alpha-023`, `runs/polished/alpha-024`, `runs/polished/alpha-025`, `runs/polished/alpha-026`, `runs/polished/alpha-027`, `runs/polished/alpha-028`
- Rejected intermediate: `runs/polished/rejected/alpha-018`, `runs/polished/rejected/alpha-022`
- Rejected dataset: `datasets/polished/rejected/alpha-018-continuation-paragraphs`

The tracked datasets/configs plus ignored local artifacts are enough to continue training when the artifacts are present locally.
