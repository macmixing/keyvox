# Casual Alpha 10

Casual alpha-10 is trained from the base model instead of continuing alpha-9. It learns from new messages in the form a dictation gives them back, with fillers, corrections, wrong periods and capitals, and missing punctuation.

## Dataset

`ModelTraining/datasets/casual/casual-alpha-10-base`, stored as `.jsonl.xz`:

| Part | Train rows | Validation rows |
|---|---|---|
| `round-c` | 23,404 | 400 |
| `round-d` | 27,891 | 400 |
| `topup` | 9,458 | uses `round-d` |
| `nudge` | 3,500 | uses `round-d` |

- The rows are teacher output, code output, and rows of the existing Casual datasets. They hold no recordings and no real person's dictation.
- Email domains were replaced with `example.com` after training. The tracked rows are otherwise the ones trained on.
- `reports/dataset_manifest.json` holds the row counts, the SHA-256 of every unpacked file, and what each part is made of.

`ModelTraining/tools/natural-rewrites/README.md` explains how to unpack the data and how it was made.

## Training

MLX LoRA at rank 16 and scale 32, with batches of 8 and 3 accumulation steps, on the dequantized weights of the Q4_K_M model the app runs. The configs are the exact ones used.

1. `cas-c`: `round-c`, 4,500 iterations from the base model.
2. `cas-d`: `round-d`, 6,000 iterations from the base model.
3. `cas-m7`: a blend of 30% `cas-c` and 70% `cas-d`.
4. `cas-e`: `topup`, 1,200 iterations from `cas-m7`.
5. `cas-f`: `nudge`, 450 iterations from `cas-e`.
6. `cas-g`: a blend of 50% `cas-e` and 50% `cas-f`. This is `casual-alpha-10`.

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
- Current checkpoint: `ModelTraining/artifacts/current/casual-lora-alpha-10/runs/cas-g/adapters.safetensors`
- Runtime GGUF: `ModelTraining/artifacts/current/casual-lora-alpha-10/casual-alpha-10-lora.gguf`
- Bundled package resource: `Packages/KeyVoxVibesAdapters/Sources/KeyVoxVibesAdapters/Resources/Adapters/casual-alpha-10-lora.gguf`
