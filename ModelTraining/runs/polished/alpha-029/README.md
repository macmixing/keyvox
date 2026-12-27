# Polished Alpha 029

Polished alpha-029 is trained from the base model instead of continuing alpha-028. It learns from new messages in the form a dictation gives them back, with fillers, corrections, wrong periods and capitals, and missing punctuation.

## Dataset

`ModelTraining/datasets/polished/alpha-029-base`, with every different row stored once:

| Part | Train rows | Validation rows |
|---|---|---|
| `round-c` | 22,952 | 374 |
| `round-d` | 15,718 | 255 |
| `topup` | 9,174 | uses `round-d` |
| `round-n` | 16,034 | 223 |
| `round-p` | 15,415 | uses `round-n` |
| `round-t` | 16,653 | uses `round-n` |
| `round-v` | 6,590 | uses `round-n` |
| `round-w` | 7,483 | uses `round-n` |
| `round-y` | 8,814 | uses `round-n` |
| `round-z` | 9,215 | uses `round-n` |
| `round-r` | 12,347 | uses `round-n` |

The parts hold 141,247 rows, and 54,829 of them are different.

The bundled adapter is trained on the first three parts. The others, and the configs `pol-n` to `pol-z`, are for the Polished adapter that will replace it, and `run_train.sh` does not use them yet.

- The rows are teacher output, code output, and rows of the existing Polished datasets. They hold no recordings and no real person's dictation.
- After training, email domains in the first three parts were replaced with `example.com`. In the later ones, rows with another address were dropped, and so were a few rows where the teacher wrote about its own rules or used a blocked word.
- `round-p` was made again after training, so its rows can differ from the ones trained on. The other tracked rows are otherwise the ones trained on.
- From `round-t` on, the training rows hold many of the validation answers of `round-n`, because each making of that round held out other recordings.
- `reports/dataset_manifest.json` holds the row counts, the SHA-256 of every unpacked file, and what each part is made of.

`ModelTraining/tools/natural-rewrites/README.md` explains how to unpack the data and how it was made.

## Training

MLX LoRA at rank 16 and scale 32, with batches of 8 and 3 accumulation steps, on the dequantized weights of the Q4_K_M model the app runs. The configs are the exact ones used.

1. `pol-c`: `round-c`, 4,500 iterations from the base model.
2. `pol-d`: `round-d`, 6,000 iterations from the base model.
3. `pol-m7`: a blend of 30% `pol-c` and 70% `pol-d`.
4. `pol-e`: `topup`, 1,200 iterations from `pol-m7`. This is `polished-alpha-029`.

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
- Current checkpoint: `ModelTraining/artifacts/current/polished-lora-alpha-029/runs/pol-e/adapters.safetensors`
- Runtime GGUF: `ModelTraining/artifacts/current/polished-lora-alpha-029/polished-alpha-029-lora.gguf`
- Bundled package resource: `Packages/KeyVoxVibesAdapters/Sources/KeyVoxVibesAdapters/Resources/Adapters/polished-alpha-029-lora.gguf`
