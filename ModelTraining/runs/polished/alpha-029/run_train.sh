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
use_data data-b-polished round-n round-n
use_data data-v-polished round-v round-t
use_data data-w-polished round-w round-t
use_data data-y-polished round-y round-t
use_data data-z-polished round-z round-t
use_data data-r-polished round-r round-t
use_messages data-k-polished polished rounds-sample
prepare_base_model

# Two rounds, each trained from the base model, then 30% of the first and 70% of the second.
train "$CONFIGS/pol-c.yaml"
train "$CONFIGS/pol-d.yaml"
blend pol-c pol-d 0.7 pol-m7

# A short top-up that continues from the blend.
train "$CONFIGS/pol-e.yaml"

# The main line: a new round from the base model on finished dictations, blended with the top-up.
train "$CONFIGS/pol-n.yaml"
blend pol-n pol-e 0.4 pol-h

# Two rounds that follow. Their configs name the same data folder.
use_data data-t-polished round-p round-n
train "$CONFIGS/pol-p.yaml"
use_data data-t-polished round-t round-t
train "$CONFIGS/pol-t.yaml"
blend pol-t pol-e 0.3 pol-u3

# Four short rounds, with some of the top-up blended in again after the first.
train "$CONFIGS/pol-v.yaml"
blend pol-v pol-e 0.35 pol-x
train "$CONFIGS/pol-w.yaml"
train "$CONFIGS/pol-y.yaml"
train "$CONFIGS/pol-z.yaml"

# The careful line continues from the top-up, and the adapter is a blend of both lines.
train "$CONFIGS/pol-r1.yaml"
blend pol-z pol-r1 0.55 pol-y5

# One long run on messages written and edited by a second teacher. The adapter is half of it and
# half of the rounds before it, which keep facts better, in the size that is released.
widen pol-y5 pol-y5-wide
train_on_messages "$CONFIGS/pol-k3.yaml"
squeeze pol-h3 "$WIDE_RANK" 0.5=pol-y5-wide 0.5=pol-k3
squeeze pol-f3 "$RELEASED_RANK" 1=pol-h3

export_runtime pol-f3 polished-alpha-029-lora.gguf
