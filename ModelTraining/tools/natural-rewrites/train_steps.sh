# Training steps that the casual-alpha-10 and polished-alpha-029 run scripts share.
# Each run script sets WORK_DIR and then calls these in order.

MODEL_TRAINING_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TOOLS_DIR="$MODEL_TRAINING_ROOT/tools/natural-rewrites"

# The last training step works at WIDE_RANK, and the released file holds RELEASED_RANK.
WIDE_RANK=32
RELEASED_RANK=24
LAST_SCALE=16
# Three quarters of the scale that the rounds before it are trained at.
EARLIER_STRENGTH=24

require_settings() {
    : "${KEYVOX_BASE_MODEL_DIR:?set it to a folder with Qwen/Qwen2.5-0.5B-Instruct}"
    : "${KEYVOX_BASE_GGUF:?set it to qwen2.5-0.5b-instruct-q4_k_m.gguf, the file the app downloads}"
    : "${KEYVOX_LLAMA_CPP_DIR:?set it to a llama.cpp checkout}"
    : "${KEYVOX_CLEANED_MESSAGES_DIR:?set it to the folder of heard_messages.sh after the cleanup}"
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

# use_messages <data folder in the configs> <style> <part with rows of the earlier rounds>
use_messages() {
    local extra=()
    [[ -n "${KEYVOX_BLOCKED_WORDS:-}" ]] && extra=(--blocked-words "$KEYVOX_BLOCKED_WORDS")
    python3 "$TOOLS_DIR/practice_set.py" "$2" \
        "$KEYVOX_CLEANED_MESSAGES_DIR/messages.base.jsonl" \
        "$KEYVOX_CLEANED_MESSAGES_DIR/sentences.base.jsonl" \
        --model-training "$MODEL_TRAINING_ROOT" \
        --output "$WORK_DIR/$1" \
        --older "$WORK_DIR/unpacked/$3/train.jsonl" \
        ${extra[@]+"${extra[@]}"}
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

# widen <run> <wide run>: the same effect at three quarters of its strength, with room to learn more
widen() {
    echo "Widening $1..."
    python3 "$TOOLS_DIR/widen_adapter.py" \
        "$WORK_DIR/runs/$1" "$WORK_DIR/runs/$2" "$EARLIER_STRENGTH" "$WIDE_RANK" "$LAST_SCALE"
}

# train_on_messages <config>: one run over a practice set, with batches by length
train_on_messages() {
    local extra=()
    [[ -n "${KEYVOX_FT_ITERS:-}" ]] && extra=(--iters "$KEYVOX_FT_ITERS")
    echo "Training $(basename "$1" .yaml)..."
    (cd "$WORK_DIR" && python3 "$TOOLS_DIR/train_adapter.py" --config "$1" ${extra[@]+"${extra[@]}"})
}

# squeeze <run to write> <rank> <share=run>...
squeeze() {
    local run="$1" rank="$2" part parts=()
    for part in "${@:3}"; do
        parts+=("${part%%=*}=$WORK_DIR/runs/${part#*=}")
    done
    echo "Writing $run at rank $rank..."
    python3 "$TOOLS_DIR/squeeze_adapters.py" \
        "$WORK_DIR/runs/$run" "$rank" "$LAST_SCALE" "${parts[@]}"
}

# export_runtime <run> <file name>: at the strength the last step was trained with
export_runtime() {
    local alpha=$((RELEASED_RANK * LAST_SCALE)) name="${2%-lora.gguf}"
    echo "Exporting $1 as $2..."
    "$TOOLS_DIR/export_adapter.sh" \
        "$WORK_DIR/runs/$1" "$alpha" "$name" "$KEYVOX_BASE_MODEL_DIR" "$KEYVOX_LLAMA_CPP_DIR"
    cp "$WORK_DIR/runs/$name/$2" "$WORK_DIR/$2"
    echo "Adapter: $WORK_DIR/$2"
}
