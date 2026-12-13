# KeyVoxTextTagger

This code-only package scores English dictation text. It depends on KeyVoxCore, which owns the edit contract, UTF-16 word boundaries and paired edit application. The post-processor does not invoke it yet. The keyboard has no dependency on this package.

Load `DictationTextTagger.load(directory:)` off the main thread and retain the result. A missing or incompatible model, invalid configuration or digest mismatch returns the Core no-op. The ASR language takes precedence over the configured fallback. Only English is enabled. Pass `includesApostrophe` from the loaded tagger to the Core applier so tokenization uses the same edge spellings for both texts.

## Inference

The case-preserving Unigram tokenizer finds a maximum-score path through the raw text, including separators. A word pools the first and last overlapping pieces from its most balanced context window. Seams can be scored as boundaries. Locked text remains encoder context. Phrase lookup runs over all pooled words and stops at locks, punctuation or non-space gaps. The scorer compares each complete alternative to retaining the heard sequence. Higher confidence wins across overlapping ranges, conflicting ties abstain, and accepted replacements supply their own casing.

The encoder serializes access to one activation workspace and one unpack buffer. Apple uses Accelerate. ARM64 on Android uses tiled NEON. Other targets use scalar C. Each projection expands signed bytes by FP16 row scales and computes in FP32. Embeddings, RMSNorm gains, the language profile and the keep margin remain FP16 on disk.

## Files

The [exporter](../../Tools/KeyVoxTextTaggerRuntime/README.md) creates a separate verification directory. It contains schema 3 `tagger_config.json`, `tokenizer.bin`, `sound-alike-groups-en.kvs` and `tagger-v1.kvdt`. The JSON binds all three maps by SHA-256 and supplies the four English thresholds. Verification weights and thresholds are untrained and stay outside shipping bundles.

- `KVD1` starts with nine little-endian UInt32 fields for vocabulary, embedding, hidden and intermediate widths, layers, heads, context, stride and profile width. [TensorWeightFile](Sources/KeyVoxTextTagger/TensorWeightFile.swift) describes the tensor order. Each linear projection stores output-major INT8 rows followed by all row scales.
- `KVS1` indexes the [training table](../../Tools/Pronunciation/TextTagger/README.md). Its little-endian UInt32 header fields give block length, key count, maximum heard word count and edge lexicon byte length. After the newline-separated apostrophe spellings, one UInt32 per block points into the records. Keys sort by UTF-8 bytes. A record contains one prefix-length byte, one candidate-count byte, the zero-terminated key suffix and ranked little-endian UInt24 target IDs. Each block starts with an independent key.
- [KVU1](../../Tools/KeyVoxTextTaggerTraining/README.md) preserves the training model's ID order. Only the lookup index and current token path need writable memory.

See the [spec](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md#english-runtime) for dimensions, measurement conditions and limits.
