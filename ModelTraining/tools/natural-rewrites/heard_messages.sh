#!/usr/bin/env bash
# Writes the stored messages down as a speech recognizer would. Every round has its own seed.
#
# usage: heard_messages.sh <output folder> <cmudict.dict> <vocabulary> <names> <words>
#
# The word lists are those of swap_sound_alikes.py. Afterwards the app's own dictation cleanup has
# to run over messages.jsonl and sentences.jsonl, and add its result to every row as "base".
set -euo pipefail

if [[ $# -ne 5 ]]; then
    sed -n 's/^# usage: /usage: /p' "$0" >&2
    exit 2
fi

OUTPUT_DIR="$1"
WORD_LISTS=(--dictionary "$2" --vocabulary "$3" --names "$4" --words "$5")
TOOLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATASET="$TOOLS_DIR/../../datasets/shared/dictated-messages"
PARTS="$OUTPUT_DIR/parts"
ROUNDS=(messages-1 messages-2 messages-3 messages-4 rambles-41 rambles-42)

mkdir -p "$PARTS"
python3 "$TOOLS_DIR/unpack_messages.py" "$DATASET" "$OUTPUT_DIR/finished"

heard=()
for round in "${ROUNDS[@]}"; do
    number="${round##*-}"
    finished="$OUTPUT_DIR/finished/$round.jsonl"
    cuts="$PARTS/$round.cuts.jsonl"
    python3 "$TOOLS_DIR/cut_messages.py" "$finished" "$cuts" "$number"
    python3 "$TOOLS_DIR/write_as_heard.py" \
        "$finished" "$PARTS/$round.heard.jsonl" $((80 + number)) 2 "${WORD_LISTS[@]}"
    python3 "$TOOLS_DIR/write_as_heard.py" \
        "$cuts" "$PARTS/$round.cuts.heard.jsonl" $((90 + number)) 1 "${WORD_LISTS[@]}"
    heard+=("$PARTS/$round.heard.jsonl" "$PARTS/$round.cuts.heard.jsonl")
done
cat "${heard[@]}" > "$OUTPUT_DIR/messages.jsonl"
python3 "$TOOLS_DIR/write_as_heard.py" \
    "$OUTPUT_DIR/finished/sentences.jsonl" "$OUTPUT_DIR/sentences.jsonl" 77 1 "${WORD_LISTS[@]}"
