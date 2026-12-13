# English text tagger build sources

[Revision and SHA-256 lock](sources.lock.json). These records and raw inputs stay outside the app and the pronunciation product. The generated table contains cased word sequences derived from the following sources.

| Source | License | Credit and use |
| --- | --- | --- |
| cmudict | BSD-2-Clause | Carnegie Mellon University, [CMU Pronouncing Dictionary](https://github.com/cmusphinx/cmudict). Pronunciation variants and G2P training. |
| scowl | MIT-like (SCOWL Copyright) | Kevin Atkinson and contributors, [SCOWL](https://github.com/en-wl/wordlist). Additional English spellings. |
| tatoeba-full | CC-BY-2.0-FR | [Tatoeba community](https://tatoeba.org/en/downloads), [terms](https://creativecommons.org/licenses/by/2.0/fr/). Filtered English sentences supply word and phrase counts. The hash covers uncompressed text in the pinned full export. |
| oasst1 | Apache-2.0 | OpenAssistant contributors, [OASST1](https://huggingface.co/datasets/OpenAssistant/oasst1). Reviewed English messages deduplicated by ID against OASST2. |
| oasst2 | Apache-2.0 | OpenAssistant contributors, [OASST2](https://huggingface.co/datasets/OpenAssistant/oasst2). Filtered English ready messages supply counts. |
| libriheavy-small | Apache-2.0 | [Libriheavy contributors](https://github.com/k2-fsa/libriheavy), [long-form small manifest](https://huggingface.co/datasets/pkufool/libriheavy_long). Filtered original book text only. |
| libriheavy-large | Apache-2.0 | [Libriheavy contributors](https://github.com/k2-fsa/libriheavy), [long-form large manifest](https://huggingface.co/datasets/pkufool/libriheavy_long). Filtered original book text only. |
| libriheavy | Apache-2.0 | [Libriheavy contributors](https://github.com/k2-fsa/libriheavy), [long-form medium manifest](https://huggingface.co/datasets/pkufool/libriheavy_long), [terms](https://www.apache.org/licenses/LICENSE-2.0). Filtered original book text only. |
| wikinews | CC-BY-2.5 | [English Wikinews contributors](https://en.wikinews.org/), [izumi-lab snapshot](https://huggingface.co/datasets/izumi-lab/wikinews-en-20230728), [terms](https://creativecommons.org/licenses/by/2.5/). Unquoted paragraphs filtered for word and phrase counts. Earlier public-domain material included. |
| wikinews-archive | CC-BY-2.5 / CC-BY-4.0 | [English Wikinews contributors](https://en.wikinews.org/), [Wikimedia dump](https://dumps.wikimedia.org/enwikinews/), [terms by date](https://en.wikinews.org/wiki/Wikinews:Copyright). Filtered unquoted paragraphs from additional published articles, including earlier public-domain text. |
| wildchat | ODC-By-1.0 | Zhao et al., [WildChat-4.8M](https://huggingface.co/datasets/allenai/WildChat-4.8M), [terms](https://opendatacommons.org/licenses/by/1-0/). Filtered English user and assistant turns from all shards supply counts in 5–180 word windows. |
| profanity-list | MIT | [David Sojevic and contributors](https://github.com/dsojevic/profanity-list), exclusion filter only. |
| hatecheck | CC-BY-4.0 | Röttger et al., [HateCheck](https://github.com/paul-rottger/hatecheck-data), [terms](https://creativecommons.org/licenses/by/4.0/). English exclusion patterns from all target groups. |
| phonetisaurus | BSD-3-Clause | Josef Novak, [Phonetisaurus](https://github.com/AdolfVonKleist/Phonetisaurus). Build-time alignment and prediction. |
| openfst | Apache-2.0 | [OpenFst](https://www.openfst.org/), build-time transducer library. |
| ngram | Apache-2.0 | [OpenGrm NGram](https://www.opengrm.org/), build-time joint sequence model. |

The complete [CMUdict notice](../../../Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/CMUDICT-LICENSE.txt) and [SCOWL copyright](../../../Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/SCOWL-COPYRIGHT.txt) cover the same revisions used here. Retain both notices with redistribution. See also the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0) and [Phase 1 evaluation credits](../../../ModelTraining/specs/text-tagger/TEXT_TAGGER_SPEC.md). Only aggregate phone-class evidence from development errors informs matching. Reference text is used for exclusion.
