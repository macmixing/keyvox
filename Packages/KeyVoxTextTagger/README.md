# KeyVoxTextTagger

This code-only package scores English dictation text. It depends on KeyVoxCore, which owns the edit contract, UTF-16 word boundaries and paired edit application. The four dictation hosts (the iOS app, the iOS Transcription AU, macOS and the Android engine) link it and inject it into `TranscriptionPostProcessor`. The keyboard has no dependency on this package.

Hosts pass their resource directory to `DictationTextTagger.load(resources:)`, which loads the `text-tagger` folder inside it, or no-op when there is no directory. The post-processor calls the factory once on a background queue and retains the result; the first tagging waits for it. `load(directory:)` loads a model directory directly. A missing or incompatible model, invalid configuration or digest mismatch returns the Core no-op. The ASR language takes precedence over the configured fallback. Only English is enabled. Pass `includesApostrophe` from the loaded tagger to the Core applier so tokenization uses the same edge spellings for both texts.

## Inference

The case-preserving Unigram tokenizer finds a maximum-score path through the raw text, including separators. The encoder averages each word's first and last pieces using the most balanced window containing both. When no window covers both, it chooses the best window for each endpoint separately. Locked text remains context.

Each batch searches one stride of word starts concurrently with encoding. The encoder pools that batch plus enough words for the longest candidate. Search sees the entire text, so a phrase may cross a window or batch boundary. A lock, punctuation or non-space gap stops the phrase. The scorer compares each complete alternative with keeping the original. Higher confidence wins across overlapping ranges globally, conflicting ties abstain, and accepted replacements supply their own casing.

The six-layer, six-head encoder projects 104-channel embeddings to width 324 and uses an 840-channel SwiGLU. It serializes access to one activation workspace and one 96 KiB unpack buffer. Apple uses tiled Accelerate matrix products. ARM64 uses NEON for weight expansion and Android uses NEON for the products. Other targets use scalar C. Each projection expands signed bytes by FP16 row scales and computes in FP32. Embeddings, RMSNorm gains, the language profile and the keep margin remain FP16 on disk.

## Files

The [exporter](../../Tools/KeyVoxTextTaggerRuntime/README.md) creates a separate verification directory. It contains schema 3 `tagger_config.json`, `tokenizer.bin`, `sound-alike-groups-en.kvs` and `tagger-v1.kvdt`. The JSON binds all three maps by SHA-256 and supplies the four English thresholds. The [English model](../../Tools/Models/text-tagger/) uses trained weights and thresholds tuned on dev. Both Apple apps copy that folder into their main bundle, where the iOS Transcription AU reads it from the containing app, and `Android/build-engine.py` stages it in `assets/swift-resources/text-tagger/`. Replacing the folder's files swaps the model; behavior, including whether sound-alike replacements apply, comes only from the configuration thresholds. Only verification directories include parity fixtures.

- `KVD1` starts with nine little-endian UInt32 fields for vocabulary, embedding, hidden and intermediate widths, layers, heads, context, stride and profile width. [TensorWeightFile](Sources/KeyVoxTextTagger/TensorWeightFile.swift) describes the tensor order. Each linear projection stores output-major INT8 rows followed by all row scales.
- `KVS2` indexes the [training table](../../Tools/Pronunciation/TextTagger/README.md). Its five little-endian UInt32 fields give block length, key count, maximum heard word count, edge lexicon bytes and codebook bytes. The apostrophe spellings and static range ANS codebooks precede the directory. Each entry stores a UInt32 block offset and a UInt16 spelling stream length. Within each independent 96-key block, spellings share ASCII-folded UTF-8 prefixes and restore exact case from position codes. A separate stream encodes ranked targets as signed differences from the source or previous target, or references an earlier rank in that block. The loader validates both streams and retains a short prefix per block for binary search.
- [KVU1](../../Tools/KeyVoxTextTaggerTraining/README.md) preserves the training model's ID order. Only the lookup index and current token path need writable memory.

See the [spec](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md#english-runtime) for dimensions, measurement conditions and limits.
