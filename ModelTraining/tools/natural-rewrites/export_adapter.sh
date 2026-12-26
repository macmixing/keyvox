#!/usr/bin/env bash
# Writes an adapter as the app's f32 GGUF file, with its strength in the file.
#
# usage: export_adapter.sh <adapter folder> <lora alpha> <released name> <base model folder> <llama.cpp folder>
#
# llama.cpp applies an adapter at alpha divided by rank. The adapters are trained at a scale of 32
# with rank 16, so an alpha of 512 is the trained strength and 384 is three quarters of it.
# The file goes to <released name>/<released name>-lora.gguf beside the adapter folder. llama.cpp
# reads the name it writes inside the file, such as "Casual Alpha 10", from that folder.
set -euo pipefail

if [[ $# -ne 5 ]]; then
    sed -n 's/^# usage: /usage: /p' "$0" >&2
    exit 2
fi

ADAPTER_DIR="${1%/}"
ALPHA="$2"
RELEASED_NAME="$3"
BASE_MODEL_DIR="$4"
LLAMA_CPP_DIR="$5"
MODEL_TRAINING_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUTPUT_DIR="$(dirname "$ADAPTER_DIR")/$RELEASED_NAME"

mkdir -p "$OUTPUT_DIR"
cp "$ADAPTER_DIR/adapters.safetensors" "$ADAPTER_DIR/adapter_config.json" "$OUTPUT_DIR/"

python3 - "$OUTPUT_DIR/adapter_config.json" "$ALPHA" <<'PY'
import json
import sys
from pathlib import Path

path, alpha = Path(sys.argv[1]), int(sys.argv[2])
config = json.loads(path.read_text(encoding="utf-8"))
config["r"] = config["lora_parameters"]["rank"]
config["lora_alpha"] = alpha
config["base_model_name_or_path"] = "Qwen/Qwen2.5-0.5B-Instruct"
path.write_text(json.dumps(config, indent=1), encoding="utf-8")
PY

python3 "$MODEL_TRAINING_ROOT/runs/polished/alpha-028/scripts/export_runtime_adapter.py" \
    --adapter-dir "$OUTPUT_DIR" \
    --base-model-dir "$BASE_MODEL_DIR" \
    --llama-cpp-dir "$LLAMA_CPP_DIR" \
    --outfile "$OUTPUT_DIR/$RELEASED_NAME-lora.gguf"
