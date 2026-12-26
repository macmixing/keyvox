# Training steps that the casual-alpha-10 and polished-alpha-029 run scripts share.
# Each run script sets WORK_DIR and then calls these in order.

MODEL_TRAINING_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TOOLS_DIR="$MODEL_TRAINING_ROOT/tools/natural-rewrites"

require_settings() {
    : "${KEYVOX_BASE_MODEL_DIR:?set it to a folder with Qwen/Qwen2.5-0.5B-Instruct}"
    : "${KEYVOX_BASE_GGUF:?set it to qwen2.5-0.5b-instruct-q4_k_m.gguf, the file the app downloads}"
    : "${KEYVOX_LLAMA_CPP_DIR:?set it to a llama.cpp checkout}"
}

# unpack_data <dataset folder> <manifest>
unpack_data() {
    echo "Unpacking and checking the dataset..."
    python3 "$TOOLS_DIR/unpack_dataset.py" "$1" "$2" "$WORK_DIR/unpacked"
}

# use_data <data folder in the configs> <training part> <validation part>
use_data() {
    mkdir -p "$WORK_DIR/$1"
    cp "$WORK_DIR/unpacked/$2/train.jsonl" "$WORK_DIR/$1/train.jsonl"
    cp "$WORK_DIR/unpacked/$3/valid.jsonl" "$WORK_DIR/$1/valid.jsonl"
}

prepare_base_model() {
    # to_bfloat16.py writes the config last.
    [[ -f "$WORK_DIR/base-q4b/config.json" ]] && return
    echo "Writing the app's base weights for training..."
    python3 "$TOOLS_DIR/dequant.py" "$KEYVOX_BASE_GGUF" "$KEYVOX_BASE_MODEL_DIR" "$WORK_DIR/base-q4"
    python3 "$TOOLS_DIR/to_bfloat16.py" "$WORK_DIR/base-q4" "$WORK_DIR/base-q4b"
}

# train <config>: the paths in the configs are relative to the work folder
train() {
    local extra=()
    [[ -n "${KEYVOX_FT_ITERS:-}" ]] && extra=(--iters "$KEYVOX_FT_ITERS")
    echo "Training $(basename "$1" .yaml)..."
    (cd "$WORK_DIR" && python3 -m mlx_lm lora --config "$1" ${extra[@]+"${extra[@]}"})
}

# blend <first run> <second run> <share of the second> <blended run>
blend() {
    echo "Blending $1 and $2 into $4..."
    python3 "$TOOLS_DIR/blend.py" \
        "$WORK_DIR/runs/$1" "$WORK_DIR/runs/$2" "$3" "$WORK_DIR/runs/$4"
}

# export_runtime <run> <file name>: three quarters of the trained strength, 384 of 512
export_runtime() {
    local alpha=384 name="${2%-lora.gguf}"
    echo "Exporting $1 as $2..."
    "$TOOLS_DIR/export_adapter.sh" \
        "$WORK_DIR/runs/$1" "$alpha" "$name" "$KEYVOX_BASE_MODEL_DIR" "$KEYVOX_LLAMA_CPP_DIR"
    cp "$WORK_DIR/runs/$name/$2" "$WORK_DIR/$2"
    echo "Adapter: $WORK_DIR/$2"
}
