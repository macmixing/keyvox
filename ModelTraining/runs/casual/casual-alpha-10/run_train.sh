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
use_data data-b-casual round-n round-n
use_data data-v-casual round-v round-t
use_data data-w-casual round-w round-t
use_data data-z-casual round-z round-t
use_messages data-k-casual casual rounds-sample
prepare_base_model

# Two rounds, each trained from the base model, then 30% of the first and 70% of the second.
train "$CONFIGS/cas-c.yaml"
train "$CONFIGS/cas-d.yaml"
blend cas-c cas-d 0.7 cas-m7

# A short top-up that continues from the blend, and a shorter one that continues from the top-up.
train "$CONFIGS/cas-e.yaml"
train "$CONFIGS/cas-f.yaml"
blend cas-e cas-f 0.5 cas-g

# A new round from the base model on finished dictations, then half of it and half of the blend.
train "$CONFIGS/cas-n.yaml"
blend cas-n cas-g 0.5 cas-h

# Two rounds that follow. Their configs name the same data folder.
use_data data-t-casual round-p round-n
train "$CONFIGS/cas-p.yaml"
use_data data-t-casual round-t round-t
train "$CONFIGS/cas-t.yaml"

# A very short round, some of the earlier blend again, and two more short rounds.
train "$CONFIGS/cas-v.yaml"
blend cas-v cas-g 0.15 cas-x
train "$CONFIGS/cas-w.yaml"
train "$CONFIGS/cas-z.yaml"

# One long run on messages written and edited by a second teacher. The adapter is half of it and
# half of the rounds before it, which keep facts better, in the size that is released.
widen cas-z cas-z-wide
train_on_messages "$CONFIGS/cas-k3.yaml"
squeeze cas-h3 "$WIDE_RANK" 0.5=cas-z-wide 0.5=cas-k3
squeeze cas-f3 "$RELEASED_RANK" 1=cas-h3

export_runtime cas-f3 casual-alpha-10-lora.gguf
