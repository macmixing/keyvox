#!/usr/bin/env bash
# The teacher writes one round of messages, their slips and their Polished versions.
#
# usage: message_round.sh <messages|rambles> <round number> <teacher> <situations> <output folder>
#
# Messages get their punctuation again after the joining. Rambling talk is written without any, and
# gets it before the slips and the Polished versions are made. A run can resume: gen_messages.py
# skips the rows it has. The finished round is <kind>-<number>.jsonl in the output folder.
set -euo pipefail

if [[ $# -ne 5 || ( "$1" != messages && "$1" != rambles ) ]]; then
    sed -n 's/^# usage: /usage: /p' "$0" >&2
    exit 2
fi

KIND="$1"
NUMBER="$2"
TEACHER="$3"
SITUATIONS="$4"
OUTPUT_DIR="$5"
TOOLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PART="$OUTPUT_DIR/parts/$KIND-$NUMBER"
SEED=$((100 + NUMBER))

mkdir -p "$OUTPUT_DIR/parts"

ask() {
    local job="$1" source="$2" output="$3"
    python3 "$TOOLS_DIR/gen_messages.py" "$job" "$TEACHER" "$source" "$output" "${@:4}"
}

punctuation() {
    python3 "$TOOLS_DIR/punctuation_edits.py" "$@"
}

# Which rows of every five get a Polished version. One in three gets slips.
if [[ "$KIND" == rambles ]]; then
    edited=(5 0 1 2)
    ask write "$SITUATIONS" "$PART.stream.jsonl" --seed "$SEED" --count 1500 --rambling
    ask punctuate "$PART.stream.jsonl" "$PART.punctuated.jsonl" --rambling
    punctuation ramble "$PART.punctuated.jsonl" "$PART.jsonl"
else
    edited=(5 0 2)
    ask write "$SITUATIONS" "$PART.jsonl" --seed "$SEED" --count 2400
fi
ask edit "$PART.jsonl" "$PART.edits.jsonl" --take "${edited[@]}"
ask slip "$PART.jsonl" "$PART.slips.jsonl" --seed "$NUMBER" --take 3 0
python3 "$TOOLS_DIR/join_messages.py" \
    "$PART.jsonl" "$PART.slips.jsonl" "$PART.edits.jsonl" "$PART.joined.jsonl"

answers=()
if [[ "$KIND" == messages ]]; then
    punctuation list "$PART.joined.jsonl" "$PART.texts.jsonl"
    ask punctuate "$PART.texts.jsonl" "$PART.answers.jsonl"
    answers=("$PART.answers.jsonl")
fi
punctuation apply "$PART.joined.jsonl" "$OUTPUT_DIR/$KIND-$NUMBER.jsonl" ${answers[@]+"${answers[@]}"}
