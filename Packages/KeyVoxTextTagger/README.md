# KeyVoxTextTagger

This code-only package scores English dictation text. It depends on KeyVoxCore, which owns the edit contract, UTF-16 word boundaries and paired edit application. The four dictation hosts (the iOS app, the iOS Transcription AU, macOS and the Android engine) link it and inject it into `TranscriptionPostProcessor`. The keyboard has no dependency on this package.

Hosts pass their resource directory to `DictationTextTagger.load(resources:)`, which loads the `text-tagger` folder inside it, or no-op when there is no directory. The post-processor calls the factory once on a background queue and retains the result; the first tagging waits for it. `load(directory:)` loads a model directory directly. A missing or incompatible model, invalid configuration or digest mismatch returns the Core no-op. The ASR language takes precedence over the configured fallback; for an engine that reports none under automatic detection, Core passes the language it identifies in the transcript. Only English is enabled. Pass `includesApostrophe` from the loaded tagger to the Core applier so tokenization uses the same edge spellings for both texts.

## Inference

The case-preserving Unigram tokenizer finds a maximum-score path through the raw text, including separators. The encoder averages each word's first and last pieces using the most balanced window containing both. When no window covers both, it chooses the best window for each endpoint separately. Locked text remains context.

Each batch pools one stride of words. It scores each word's casing, and the sentence break before a word only where the input marks a chunk join. Boundary edits come before casing edits. A word's score depends only on its own token range and the text length, so batches never change a score.

## Edits

The tagger makes two edits and never adds a mark, comma or capital:

- **Join a falsely split sentence.** Engines transcribe audio split at long pauses one chunk at a time, and a chunk that ends with a sentence mark meets the next at a chunk join. The input names the engine and the words whose break sits at a chunk join ([`DictationChunkJoins`](../KeyVoxCore/Sources/KeyVoxCore/Transcription/TextTagging/DictationChunkJoins.swift) finds them in the paragraphs rendering). The break is replaced with a space when the chance that it is wrong, P(remove) + P(comma), is strictly above that engine's cut-off. Each engine has two: when the host re-decoded the dictation's long pauses while the user was talking (KeyVoxCore's seam re-decode), a join the re-decode confirmed uses the `redecode` cut-off and every other join keeps its mark; without re-decodes every join uses the `tagger` cut-off. Breaks inside a chunk, engines without cut-offs and inputs without an engine are never joined. KeyVoxCore's `DictationJoinedWordCasing` then lowercases the next word when it is an ordinary dictionary word with only an initial capital, using the same name-aware check as Whisper's chunk assembly; names keep their capital.
- **Lowercase a stray capital.** A word is lowercased when P(lowercase) is strictly above the lowercase cut-off. The shipped cut-off is 1, which turns this edit off.

The six-layer, six-head encoder projects 104-channel embeddings to width 324 and uses an 840-channel SwiGLU. It serializes access to one activation workspace and one 96 KiB unpack buffer. Apple uses tiled Accelerate matrix products. ARM64 uses NEON for weight expansion and Android uses NEON for the products. Other targets use scalar C. Each projection expands signed bytes by FP16 row scales and computes in FP32. Embeddings, RMSNorm gains and the language profile remain FP16 on disk.

## Files

The [exporter](../../Tools/KeyVoxTextTaggerRuntime/README.md) creates a separate verification directory. It contains schema 6 `tagger_config.json`, `tokenizer.bin`, `apostrophes-en.txt` and `tagger-v1.kvdt`. The JSON binds the other three files by SHA-256 and supplies the English cut-offs: per engine (`whisper`, `parakeet`) a `tagger` and a `redecode` join cut-off, and a lowercase cut-off. The [English model](../../Tools/Models/text-tagger/) uses trained weights and cut-offs chosen on dev. Both Apple apps copy that folder into their main bundle, where the iOS Transcription AU reads it from the containing app, and `Android/build-engine.py` stages it in `assets/swift-resources/text-tagger/`. Replacing the folder's files swaps the model; which edits apply comes only from the configuration cut-offs. Only verification directories include parity fixtures.

- `KVD2` starts with nine little-endian UInt32 fields for vocabulary, embedding, hidden and intermediate widths, layers, heads, context, stride and profile width. [TensorWeightFile](Sources/KeyVoxTextTagger/TensorWeightFile.swift) describes the tensor order. Each linear projection stores output-major INT8 rows followed by all row scales.
- `apostrophes-en.txt` is UTF-8 text with one lowercase spelling per line and no trailing newline. Each spelling begins or ends with an apostrophe, such as `'cause`. Word splitting keeps those apostrophes attached to the word.
- [KVU1](../../Tools/KeyVoxTextTaggerTraining/README.md) preserves the training model's ID order. Only the lookup index and current token path need writable memory.

See the [spec](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md#english-runtime) for dimensions, measurement conditions and limits.
