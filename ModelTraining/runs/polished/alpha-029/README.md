# Polished Alpha 029

Polished alpha-029 is trained from the base model instead of continuing alpha-028. It learns from new messages in the form a dictation gives them back, with fillers, corrections, wrong periods and capitals, and missing punctuation. The later rounds learn from dictations that a teacher model finished without seeing the message behind them, and the last step from messages that a second teacher wrote and edited.

## Dataset

`ModelTraining/datasets/polished/alpha-029-base`, with every different row stored once:

| Part | Train rows | Validation rows |
|---|---|---|
| `round-c` | 22,932 | 374 |
| `round-d` | 15,690 | 255 |
| `topup` | 9,165 | uses `round-d` |
| `round-n` | 15,970 | 222 |
| `round-p` | 15,371 | uses `round-n` |
| `round-t` | 16,613 | 200 |
| `round-v` | 6,577 | uses `round-t` |
| `round-w` | 7,471 | uses `round-t` |
| `round-y` | 8,790 | uses `round-t` |
| `round-z` | 9,189 | uses `round-t` |
| `round-r` | 12,330 | uses `round-t` |
| `rounds-sample` | 20,927 | none |

The parts hold 162,076 rows, and 54,723 of them are different.

The last step also uses `ModelTraining/datasets/shared/dictated-messages`, which both styles share: 11,638 finished messages and 14,998 short sentences. They are stored once each. As dictations, and together with `rounds-sample`, they were 68,401 practice rows:

| Rows | Train | Held out |
|---|---|---|
| New messages, as they are heard | 47,401 | 1,119, of which 600 are used |
| `rounds-sample`: rows of the rounds above | 21,000 | none |

- The rows are teacher output, code output, and rows of the existing Polished datasets. They hold no recordings and no real person's dictation.
- `round-n` holds finished dictations, sound-alike words, long dictations and older rows. `round-p` and `round-t` add swearing that is repeated on purpose and amounts in lists and rates. `round-v`, `round-w`, `round-y` and `round-z` are short sets for a few forms. `round-y` also keeps contractions, and `round-z` evens out family words.
- `round-r` holds amounts, sound-alike words, swearing and answers that stay close to what was said.
- After training, written email domains in the first three parts were replaced with `example.com`. In every part, rows with another written or spoken address were dropped. In the later ones, so were a few rows where the teacher wrote about its own rules or used a blocked word.
- `round-p` was made again after training, so its rows can differ from the ones trained on. One answer of `round-t` was trained on without the first letter of a word, and has been corrected. The other tracked rows are otherwise the ones trained on.
- Validation loss is a result on unseen messages only for `pol-c` and `pol-d`, and not quite there: longer training answers hold 3 of the 374 validation answers of `round-c` and 17 of the 255 of `round-d`. From `pol-e` on it is not: `round-c`, which is part of `pol-m7`, practiced 138 of the 255 answers. `pol-n` starts over from the base model, but `round-n` practices 23 of its own 222, and `round-t` is checked on 200 answers of which `round-n` practiced 199.
- The new messages are output of a second teacher, Gemma 4 26B A4B, and sentences of the Common Voice sentence collection. Nobody dictated them.
- `rounds-sample` lists 20,927 rows. The other 73 of the 21,000 held an address and were dropped after training. So were five of the new messages and two sentences. Dropping them moves the random damage of the messages after them, so a practice set made from the tracked files is like the one trained on, but not the same. It also holds rows that overlap a test message, which were 161, because the test files are not in the repository.
- `practice_set.py` holds a message out in every version of it, and `pol-k3` was checked on 200 of the held-out rows. One of their answers is also part of a longer training answer.
- `reports/dataset_manifest.json` holds the row counts, the SHA-256 of every unpacked file, and what each part is made of.

`ModelTraining/tools/natural-rewrites/README.md` explains how to unpack the data and how it was made.

## Training

All steps run on the dequantized weights of the Q4_K_M model the app runs, and the configs are the exact ones used. The first 16 train with MLX LoRA at rank 16 and scale 32, with batches of 8 and 3 accumulation steps.

1. `pol-c`: `round-c`, 4,500 iterations from the base model.
2. `pol-d`: `round-d`, 6,000 iterations from the base model.
3. `pol-m7`: a blend of 30% `pol-c` and 70% `pol-d`.
4. `pol-e`: `topup`, 1,200 iterations from `pol-m7`.

The main line, which writes better:

5. `pol-n`: `round-n`, 6,600 iterations from the base model.
6. `pol-h`: a blend of 60% `pol-n` and 40% `pol-e`.
7. `pol-p`: `round-p`, 3,600 iterations from `pol-h`.
8. `pol-t`: `round-t`, 3,000 iterations from `pol-p`.
9. `pol-u3`: a blend of 70% `pol-t` and 30% `pol-e`.
10. `pol-v`: `round-v`, 450 iterations from `pol-u3`.
11. `pol-x`: a blend of 65% `pol-v` and 35% `pol-e`.
12. `pol-w`: `round-w`, 700 iterations from `pol-x`.
13. `pol-y`: `round-y`, 800 iterations from `pol-w`.
14. `pol-z`: `round-z`, 600 iterations from `pol-y`.

The careful line, which keeps facts better, and the blend of both:

15. `pol-r1`: `round-r`, 1,800 iterations from `pol-e`.
16. `pol-y5`: a blend of 45% `pol-z` and 55% `pol-r1`.

The last step, on the new messages:

17. `pol-y5-wide`: the same effect as `pol-y5` at three quarters of its strength, widened to rank 32 (`widen_adapter.py`).
18. `pol-k3`: 68,401 rows in one run of 3,902 steps from `pol-y5-wide`, at rank 32 and scale 16 (`train_adapter.py`). Its validation loss went from 0.120 to 0.050.
19. `pol-g3`: a blend of 75% `pol-y5-wide` and 25% `pol-k3`, squeezed to rank 24 in the same step (`squeeze_adapters.py`), which keeps 89% of the effect. This is `polished-alpha-029`.

The runtime file is f16, with rank 24 and an alpha of 384. That is the strength the last run was trained at. `reports/experiments.md` has the measurements behind these steps, and what was tried and dropped.

## Run

```bash
export KEYVOX_BASE_MODEL_DIR=<folder-with-Qwen2.5-0.5B-Instruct>
export KEYVOX_BASE_GGUF=<qwen2.5-0.5b-instruct-q4_k_m.gguf>
export KEYVOX_LLAMA_CPP_DIR=<llama.cpp-checkout>
export KEYVOX_CLEANED_MESSAGES_DIR=<folder-of-heard_messages.sh-after-the-cleanup>
./run_train.sh
```

`KEYVOX_CLEANED_MESSAGES_DIR` holds `messages.base.jsonl` and `sentences.base.jsonl`. The tools README explains how to make them. `KEYVOX_BLOCKED_WORDS` can name the file of blocked words.

## Promotion

`ModelTraining/README.md` lists the checks to do before a Polished adapter is promoted.

- Prompt: `ModelTraining/prompts/polished/polished_runtime_short.txt`
- Current checkpoint: `ModelTraining/artifacts/current/polished-lora-alpha-029/runs/pol-g3/adapters.safetensors`
- Runtime GGUF: `ModelTraining/artifacts/current/polished-lora-alpha-029/polished-alpha-029-lora.gguf`
- Bundled package resource: `Packages/KeyVoxVibesAdapters/Sources/KeyVoxVibesAdapters/Resources/Adapters/polished-alpha-029-lora.gguf`
