# English text tagger build sources

[Revision and SHA-256 lock](sources.lock.json). These records and raw inputs stay outside the app and the pronunciation product. The English training text and the shipped list of spellings with an edge apostrophe derive from the following sources.

| Source | License | Credit and use |
| --- | --- | --- |
| cmudict | BSD-2-Clause | Carnegie Mellon University, [CMU Pronouncing Dictionary](https://github.com/cmusphinx/cmudict). Spellings with a leading or trailing apostrophe. |
| tatoeba-full | CC-BY-2.0-FR | [Tatoeba community](https://tatoeba.org/en/downloads), [terms](https://creativecommons.org/licenses/by/2.0/fr/). Filtered English sentences supply training text. The hash covers uncompressed text in the pinned full export. |
| oasst1 | Apache-2.0 | OpenAssistant contributors, [OASST1](https://huggingface.co/datasets/OpenAssistant/oasst1). Reviewed English messages deduplicated by ID against OASST2. |
| oasst2 | Apache-2.0 | OpenAssistant contributors, [OASST2](https://huggingface.co/datasets/OpenAssistant/oasst2). Filtered English ready messages supply training text. |
| libriheavy-small | Apache-2.0 | [Libriheavy contributors](https://github.com/k2-fsa/libriheavy), [long-form small manifest](https://huggingface.co/datasets/pkufool/libriheavy_long). Filtered original book text only. |
| libriheavy-large | Apache-2.0 | [Libriheavy contributors](https://github.com/k2-fsa/libriheavy), [long-form large manifest](https://huggingface.co/datasets/pkufool/libriheavy_long). Filtered original book text only. |
| libriheavy | Apache-2.0 | [Libriheavy contributors](https://github.com/k2-fsa/libriheavy), [long-form medium manifest](https://huggingface.co/datasets/pkufool/libriheavy_long), [terms](https://www.apache.org/licenses/LICENSE-2.0). Filtered original book text only. |
| wikinews | CC-BY-2.5 | [English Wikinews contributors](https://en.wikinews.org/), [izumi-lab snapshot](https://huggingface.co/datasets/izumi-lab/wikinews-en-20230728), [terms](https://creativecommons.org/licenses/by/2.5/). Unquoted paragraphs filtered for training text. Earlier public-domain material included. |
| wikinews-archive | CC-BY-2.5 / CC-BY-4.0 | [English Wikinews contributors](https://en.wikinews.org/), [Wikimedia dump](https://dumps.wikimedia.org/enwikinews/), [terms by date](https://en.wikinews.org/wiki/Wikinews:Copyright). Filtered unquoted paragraphs from additional published articles, including earlier public-domain text. |
| wildchat | ODC-By-1.0 | Zhao et al., [WildChat-4.8M](https://huggingface.co/datasets/allenai/WildChat-4.8M), [terms](https://opendatacommons.org/licenses/by/1-0/). Filtered English user and assistant turns from all shards supply training text in 5–180 word windows. |
| profanity-list | MIT | [David Sojevic and contributors](https://github.com/dsojevic/profanity-list), exclusion filter only. |
| hatecheck | CC-BY-4.0 | Röttger et al., [HateCheck](https://github.com/paul-rottger/hatecheck-data), [terms](https://creativecommons.org/licenses/by/4.0/). English exclusion patterns from all target groups. |

The two output layers of the shipped model were trained on real speech instead, pinned in [dictation-speech.json](../../../ModelTraining/datasets/text-tagger/dictation-speech.json): VoxPopuli (CC0 1.0), the AMI Meeting Corpus (CC BY 4.0), the ICSI Meeting Corpus (CC BY 4.0), and LibriSpeech with the LibriSpeech-PC transcripts (CC BY 4.0). Qwen3-4B (Apache 2.0) checked offline which period labels to trust. The [third-party notices](../../../THIRD_PARTY_NOTICES.md#english-dictation-tagger-and-tokenizer) carry their credits.

The pinned shards that trained the shipped weights also drew substitutions from a since-removed sound-alike table built with SCOWL spellings (Kevin Atkinson and contributors, [SCOWL Copyright](../../../Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/SCOWL-COPYRIGHT.txt)). Revision `5cf2cd18` pins that source.

The complete [CMUdict notice](../../../Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/CMUDICT-LICENSE.txt) covers the same revision used here. Retain it with redistribution. See also the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0) and [Phase 1 evaluation credits](../../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md). Reference text is used for exclusion.
