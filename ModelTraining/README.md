# KeyVox Model Training

This folder contains training materials for local model adapters and the [English dictation tagger](specs/text-tagger/TEXT_TAGGER_SPEC.md).

## Tracked

- `datasets/`
  - JSONL adapter data, dictation evaluation sources and English tagger corpus, tokenizer and corruption manifests.
- `prompts/`
  - Runtime and training prompts used by adapter runs.
- `specs/`
  - Human-readable behavior specs.
- `runs/`
  - Reproducible run scripts, configs, manifests, and lineage docs.

## Ignored

- `artifacts/`
  - `text-tagger/` holds local audio, panel decisions, references and provider outputs. Its `english/` directory caches the [tagger build](../Tools/Pronunciation/TextTagger/README.md) inputs, filtered text and pronunciation variants. Its `training/` directory holds the [training pipeline](../Tools/KeyVoxTextTaggerTraining/README.md) inventory, SentencePiece model and compressed training shards indexed by [the shard manifest](datasets/text-tagger/shards.json). The source table and its configuration live in `datasets/text-tagger/`. The four runtime files live in `Tools/Models/text-tagger/`.
  - `text-tagger/runtime/` holds the [verification export](../Tools/KeyVoxTextTaggerRuntime/README.md), including the indexed English table, exported weights, configuration and PyTorch references. `text-tagger/phase5/` holds the teacher, cached states, checkpoints and dev replay.
  - Local adapter checkpoints, converted GGUF files, and training outputs.
  - `artifacts/current/` should only contain the promoted local artifact cache for the current adapter in each style.
  - Older promoted artifacts belong in `artifacts/archive/`; rejected experiments belong in `artifacts/rejected/` only when they are intentionally preserved for diagnosis.
- `models/`
  - Local base model files used for training or testing.

Tracked `datasets/` and `runs/` are the reproducible source of truth. Ignored artifacts are a local cache. The bundled runtime GGUF under `Packages/KeyVoxVibesAdapters` is the app-shipped adapter artifact and should be tracked.

## Current Polished Adapter

- Current run: `runs/polished/alpha-028`
- Base dataset: `datasets/polished/alpha-010-base`
- Continuation dataset: `datasets/polished/alpha-028-continuation-casual-reductions`
- Runtime app resource: `Packages/KeyVoxVibesAdapters/Sources/KeyVoxVibesAdapters/Resources/Adapters/polished-alpha-028-lora.gguf`

## Current Casual Adapter

- Current run: `runs/casual/casual-alpha-9`
- Base dataset: `datasets/casual/casual-alpha-1-base`
- Continuation datasets: `datasets/casual/casual-alpha-2-continuation-times`, `datasets/casual/casual-alpha-3-continuation-time-money-guards`, `datasets/casual/casual-alpha-4-continuation-spoken-years`, `datasets/casual/casual-alpha-5-continuation-money-boundaries`, `datasets/casual/casual-alpha-6-continuation-money-negation-boundaries`, `datasets/casual/casual-alpha-7-continuation-money-time-coverage`, `datasets/casual/casual-alpha-8-continuation-address-time-guards`, `datasets/casual/casual-alpha-9-continuation-rating-unlearn`
- Runtime app resource: `Packages/KeyVoxVibesAdapters/Sources/KeyVoxVibesAdapters/Resources/Adapters/casual-alpha-9-lora.gguf`

## Polished Run Status

- Current: `runs/polished/alpha-028`
- Previously promoted: `runs/polished/alpha-017`, `runs/polished/alpha-019`, `runs/polished/alpha-020`, `runs/polished/alpha-021`, `runs/polished/alpha-023`, `runs/polished/alpha-024`, `runs/polished/alpha-025`, `runs/polished/alpha-026`, `runs/polished/alpha-027`
- Rejected intermediate: `runs/polished/rejected/alpha-018`, `runs/polished/rejected/alpha-022`
- Rejected dataset: `datasets/polished/rejected/alpha-018-continuation-paragraphs`

The tracked datasets/configs plus ignored local artifacts are enough to continue training when the artifacts are present locally.
