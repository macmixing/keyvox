# KeyVoxTextTagger

This code-only package finds wrong sentence periods and stray capitals in English dictation from the text alone. It depends on KeyVoxCore, which owns the edit contract, UTF-16 word boundaries and paired edit application. The four dictation hosts (the iOS app, the iOS Transcription AU, macOS and the Android engine) link it and inject it into `TranscriptionPostProcessor`. The keyboard has no dependency on this package.

Hosts pass their resource directory to `DictationTextTagger.load(resources:)`, which loads the `text-tagger` folder inside it, or no-op when there is no directory. The post-processor calls the factory once on a background queue and retains the result; the first tagging waits for it. `load(directory:)` loads a model directory directly. A missing or incompatible model, invalid configuration or digest mismatch returns the Core no-op. The ASR language takes precedence over the configured fallback; for an engine that reports none under automatic detection, Core passes the language it identifies in the transcript. Only English is enabled. Pass `includesApostrophe` from the loaded tagger to the Core applier so tokenization uses the same edge spellings for both texts.

## Inference

The case-preserving Unigram tokenizer finds a maximum-score path through the raw text, including separators. The encoder averages each word's first and last pieces using the most balanced window containing both. When no window covers both, it chooses the best window for each endpoint separately. Locked text remains context.

## Edits

The tagger makes two edits from the text alone. It never adds a mark, a comma or a capital. It works the same for every engine and has one cut-off per edit.

**Wrong periods.** It judges every sentence period that is followed by a word, never a question mark or an exclamation mark. A period that closes an initial or a title without a vowel is not a sentence period. The period is replaced with a space when the chance that it is wrong, 1 − P(keep), is strictly above `wrong_period`. The head also says what happens to the word that opened the second sentence: a word with only an initial capital is lowercased when P(join and lower) is above P(join and keep), so names keep their capital.

**Stray capitals.** It judges a word with only an initial capital after another word or a comma inside a sentence. It leaves titles and names of several words alone by skipping a word beside another capitalized one, whether directly or across the short lowercase words titles contain. Two cases still count: a capital right after a frequent word that opens the sentence, and a very frequent word after any capitalized word. Only a word whose lowercase spelling is a single tokenizer piece is judged, and only when that piece is one of the 500 most frequent or the tokenizer scores the lowercase spelling well above the capitalized one. The word is lowercased when P(stray) is strictly above `stray_capital`.

Each edit has one small [head](Sources/KeyVoxTextTagger/ResidualHead.swift) on the encoder: a linear layer over the word's output, plus a correction with one hidden layer that also reads the outputs of the neighboring words. Both layers read a constant after the outputs in place of a bias.

| Head | Encoder outputs | Classes | Hidden |
| --- | --- | --- | ---: |
| Wrong period | The word after the period, the word before it, the period | Keep, join and lower, join and keep the capital | 192 |
| Stray capital | The word, the word before it | Keep, lower | 96 |

The six-layer, six-head encoder projects 104-channel embeddings to width 324 and uses an 840-channel SwiGLU. It serializes access to one activation workspace and one 96 KiB unpack buffer. Apple uses tiled Accelerate matrix products. ARM64 uses NEON for weight expansion and Android uses NEON for the products. Other targets use scalar C. Each projection expands signed bytes by FP16 row scales and computes in FP32. Embeddings and RMSNorm gains remain FP16 on disk.

## Files

The [exporter](../../Tools/KeyVoxTextTaggerRuntime/README.md) creates a separate verification directory. It contains schema 8 `tagger_config.json`, `tokenizer.bin`, `apostrophes-en.txt` and `tagger-v1.kvdt`. The JSON binds the other three files by SHA-256 and supplies the two cut-offs, `wrong_period` and `stray_capital`. The [English model](../../Tools/Models/text-tagger/) uses trained weights and cut-offs chosen on speakers left out of training. Both Apple apps copy that folder into their main bundle, where the iOS Transcription AU reads it from the containing app, and `Android/build-engine.py` stages it in `assets/swift-resources/text-tagger/`. Replacing the folder's files swaps the model. Only verification directories include parity fixtures.

- `KVD5` starts with ten little-endian UInt32 fields for vocabulary, embedding, hidden and intermediate widths, layers, heads, context, stride and the hidden sizes of the period and stray-capital heads. [TensorWeightFile](Sources/KeyVoxTextTagger/TensorWeightFile.swift) describes the tensor order. Each linear projection stores output-major INT8 rows followed by all row scales.
- `apostrophes-en.txt` is UTF-8 text with one lowercase spelling per line and no trailing newline. Each spelling begins or ends with an apostrophe, such as `'cause`. Word splitting keeps those apostrophes attached to the word.
- [KVU1](../../Tools/KeyVoxTextTaggerTraining/README.md) preserves the training model's ID order. Only the lookup index and current token path need writable memory.

See the [spec](../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md#english-runtime) for dimensions, measurement conditions and limits.
