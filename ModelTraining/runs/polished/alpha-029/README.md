# Polished Alpha 029

Polished alpha-029 is trained from the base model instead of continuing alpha-028. It learns from new messages in the form a dictation gives them back, with fillers, corrections, wrong periods and capitals, and missing punctuation.

## Dataset

`ModelTraining/datasets/polished/alpha-029-base`, stored as `.jsonl.xz`:

| Part | Train rows | Validation rows |
|---|---|---|
| `round-c` | 22,952 | 374 |
| `round-d` | 15,718 | 255 |
| `topup` | 9,174 | uses `round-d` |

- The rows are teacher output, code output, and rows of the existing Polished datasets. They hold no recordings and no real person's dictation.
- Email domains were replaced with `example.com` after training. The tracked rows are otherwise the ones trained on.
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
