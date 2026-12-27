# Casual Alpha 10

Casual alpha-10 is trained from the base model instead of continuing alpha-9. It learns from new messages in the form a dictation gives them back, with fillers, corrections, wrong periods and capitals, and missing punctuation. The later rounds learn from dictations that a teacher model finished without seeing the message behind them.

## Dataset

`ModelTraining/datasets/casual/casual-alpha-10-base`, with every different row stored once:

| Part | Train rows | Validation rows |
|---|---|---|
| `round-c` | 23,384 | 400 |
| `round-d` | 27,811 | 399 |
| `topup` | 9,433 | uses `round-d` |
| `nudge` | 3,493 | uses `round-d` |
| `round-n` | 20,889 | 254 |
| `round-p` | 20,038 | uses `round-n` |
| `round-t` | 21,275 | 240 |
| `round-v` | 6,082 | uses `round-t` |
| `round-w` | 6,584 | uses `round-t` |
| `round-z` | 7,076 | uses `round-t` |

The parts hold 147,358 rows, and 66,844 of them are different.

- The rows are teacher output, code output, and rows of the existing Casual datasets. They hold no recordings and no real person's dictation.
- `round-n` holds finished dictations, sound-alike words, long dictations and older rows. `round-p` and `round-t` add swearing that is repeated on purpose and amounts in lists and rates. `round-v`, `round-w` and `round-z` are short sets for a few forms, and `round-z` also evens out family words.
- After training, written email domains in the first four parts were replaced with `example.com`. In every part, rows with another written or spoken address were dropped. In the later ones, so were a few rows where the teacher wrote about its own rules or used a blocked word.
- `round-p` was made again after training, so its rows can differ from the ones trained on. The other tracked rows are otherwise the ones trained on.
- Validation loss is a result on unseen messages only for `cas-c` and `cas-d`, and not quite for the second: longer training answers hold 21 of the 399 validation answers of `round-d`. From `cas-e` on it is not: `round-c`, which is part of `cas-m7`, practiced 150 of the 399 answers. `cas-n` starts over from the base model, but `round-n` practices 39 of its own 254, and `round-t` is checked on 240 answers of which `round-n` practiced 231.
- `reports/dataset_manifest.json` holds the row counts, the SHA-256 of every unpacked file, and what each part is made of.

`ModelTraining/tools/natural-rewrites/README.md` explains how to unpack the data and how it was made.

## Training

MLX LoRA at rank 16 and scale 32, with batches of 8 and 3 accumulation steps, on the dequantized weights of the Q4_K_M model the app runs. The configs are the exact ones used.

1. `cas-c`: `round-c`, 4,500 iterations from the base model.
2. `cas-d`: `round-d`, 6,000 iterations from the base model.
3. `cas-m7`: a blend of 30% `cas-c` and 70% `cas-d`.
4. `cas-e`: `topup`, 1,200 iterations from `cas-m7`.
5. `cas-f`: `nudge`, 450 iterations from `cas-e`.
6. `cas-g`: a blend of 50% `cas-e` and 50% `cas-f`.
7. `cas-n`: `round-n`, 6,600 iterations from the base model.
8. `cas-h`: a blend of 50% `cas-n` and 50% `cas-g`.
9. `cas-p`: `round-p`, 3,900 iterations from `cas-h`.
10. `cas-t`: `round-t`, 3,600 iterations from `cas-p`.
11. `cas-v`: `round-v`, 450 iterations from `cas-t`.
12. `cas-x`: a blend of 85% `cas-v` and 15% `cas-g`.
13. `cas-w`: `round-w`, 700 iterations from `cas-x`.
14. `cas-z`: `round-z`, 600 iterations from `cas-w`. This is `casual-alpha-10`.

The runtime file is f32, with an alpha of 384. That is three quarters of the trained strength of 512.

## Run

```bash
export KEYVOX_BASE_MODEL_DIR=<folder-with-Qwen2.5-0.5B-Instruct>
export KEYVOX_BASE_GGUF=<qwen2.5-0.5b-instruct-q4_k_m.gguf>
export KEYVOX_LLAMA_CPP_DIR=<llama.cpp-checkout>
./run_train.sh
```

## Promotion

- Prompt: `ModelTraining/prompts/casual/casual_runtime_short.txt`
- Current checkpoint: `ModelTraining/artifacts/current/casual-lora-alpha-10/runs/cas-z/adapters.safetensors`
- Runtime GGUF: `ModelTraining/artifacts/current/casual-lora-alpha-10/casual-alpha-10-lora.gguf`
- Bundled package resource: `Packages/KeyVoxVibesAdapters/Sources/KeyVoxVibesAdapters/Resources/Adapters/casual-alpha-10-lora.gguf`
