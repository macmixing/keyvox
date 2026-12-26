#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT_DIR/../../../tools/natural-rewrites/train_steps.sh"

WORK_DIR="${KEYVOX_FT_WORK_DIR:-$MODEL_TRAINING_ROOT/artifacts/current/polished-lora-alpha-029}"
mkdir -p "$WORK_DIR"
WORK_DIR="$(cd "$WORK_DIR" && pwd)"
CONFIGS="$ROOT_DIR/configs"

require_settings
unpack_data "$MODEL_TRAINING_ROOT/datasets/polished/alpha-029-base" \
    "$ROOT_DIR/reports/dataset_manifest.json"
use_data data-c-polished round-c round-c
use_data data-d-polished round-d round-d
use_data data-e-polished topup round-d
prepare_base_model

# Two rounds, each trained from the base model, then 30% of the first and 70% of the second.
train "$CONFIGS/pol-c.yaml"
train "$CONFIGS/pol-d.yaml"
blend pol-c pol-d 0.7 pol-m7

# A short top-up that continues from the blend.
train "$CONFIGS/pol-e.yaml"

export_runtime pol-e polished-alpha-029-lora.gguf
