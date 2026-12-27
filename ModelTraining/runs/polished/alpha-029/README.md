# Polished Alpha 029

Polished alpha-029 is trained from the base model instead of continuing alpha-028. It learns from new messages in the form a dictation gives them back, with fillers, corrections, wrong periods and capitals, and missing punctuation. The later rounds learn from dictations that a teacher model finished without seeing the message behind them.

## Dataset

`ModelTraining/datasets/polished/alpha-029-base`, with every different row stored once:

| Part | Train rows | Validation rows |
|---|---|---|
| `round-c` | 22,952 | 374 |
| `round-d` | 15,718 | 255 |
| `topup` | 9,174 | uses `round-d` |
| `round-n` | 16,034 | 223 |
| `round-p` | 15,415 | uses `round-n` |
| `round-t` | 16,653 | 202 |
| `round-v` | 6,590 | uses `round-t` |
| `round-w` | 7,483 | uses `round-t` |
| `round-y` | 8,814 | uses `round-t` |
| `round-z` | 9,215 | uses `round-t` |
| `round-r` | 12,347 | uses `round-t` |

The parts hold 141,449 rows, and 54,847 of them are different.

- The rows are teacher output, code output, and rows of the existing Polished datasets. They hold no recordings and no real person's dictation.
- `round-n` holds finished dictations, sound-alike words, long dictations and older rows. `round-p` and `round-t` add swearing that is repeated on purpose and amounts in lists and rates. `round-v`, `round-w`, `round-y` and `round-z` are short sets for a few forms. `round-y` also keeps contractions, and `round-z` evens out family words.
- `round-r` holds amounts, sound-alike words, swearing and answers that stay close to what was said.
- After training, email domains in the first three parts were replaced with `example.com`. In the later ones, rows with another address were dropped, and so were a few rows where the teacher wrote about its own rules or used a blocked word.
- `round-p` was made again after training, so its rows can differ from the ones trained on. The other tracked rows are otherwise the ones trained on.
- `round-t` holds out other recordings than `round-n`. The rounds before it practiced many of its validation answers, and it practices many of those of `round-n`. Validation loss from `round-t` on is therefore not a result on unseen messages.
- `reports/dataset_manifest.json` holds the row counts, the SHA-256 of every unpacked file, and what each part is made of.

`ModelTraining/tools/natural-rewrites/README.md` explains how to unpack the data and how it was made.

## Training

MLX LoRA at rank 16 and scale 32, with batches of 8 and 3 accumulation steps, on the dequantized weights of the Q4_K_M model the app runs. The configs are the exact ones used.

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
16. `pol-y5`: a blend of 45% `pol-z` and 55% `pol-r1`. This is `polished-alpha-029`.

The runtime file is f32, with an alpha of 384. That is three quarters of the trained strength of 512.

## Run

```bash
export KEYVOX_BASE_MODEL_DIR=<folder-with-Qwen2.5-0.5B-Instruct>
export KEYVOX_BASE_GGUF=<qwen2.5-0.5b-instruct-q4_k_m.gguf>
export KEYVOX_LLAMA_CPP_DIR=<llama.cpp-checkout>
./run_train.sh
```

## Promotion

- Prompt: `ModelTraining/prompts/polished/polished_runtime_short.txt`
- Current checkpoint: `ModelTraining/artifacts/current/polished-lora-alpha-029/runs/pol-y5/adapters.safetensors`
- Runtime GGUF: `ModelTraining/artifacts/current/polished-lora-alpha-029/polished-alpha-029-lora.gguf`
- Bundled package resource: `Packages/KeyVoxVibesAdapters/Sources/KeyVoxVibesAdapters/Resources/Adapters/polished-alpha-029-lora.gguf`
