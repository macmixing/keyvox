#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT_DIR/../../../tools/natural-rewrites/train_steps.sh"

WORK_DIR="${KEYVOX_FT_WORK_DIR:-$MODEL_TRAINING_ROOT/artifacts/current/casual-lora-alpha-10}"
mkdir -p "$WORK_DIR"
WORK_DIR="$(cd "$WORK_DIR" && pwd)"
CONFIGS="$ROOT_DIR/configs"

require_settings
unpack_data "$MODEL_TRAINING_ROOT/datasets/casual/casual-alpha-10-base" \
    "$ROOT_DIR/reports/dataset_manifest.json"
use_data data-c-casual round-c round-c
use_data data-d-casual round-d round-d
use_data data-e-casual topup round-d
use_data data-f-casual nudge round-d
prepare_base_model

# Two rounds, each trained from the base model, then 30% of the first and 70% of the second.
train "$CONFIGS/cas-c.yaml"
train "$CONFIGS/cas-d.yaml"
blend cas-c cas-d 0.7 cas-m7

# A short top-up that continues from the blend, and a shorter one that continues from the top-up.
train "$CONFIGS/cas-e.yaml"
train "$CONFIGS/cas-f.yaml"
blend cas-e cas-f 0.5 cas-g

export_runtime cas-g casual-alpha-10-lora.gguf
