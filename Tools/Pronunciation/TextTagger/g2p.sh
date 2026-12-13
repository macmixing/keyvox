#!/usr/bin/env bash
# Joint grapheme/phone 6-gram. Missing binaries or empty predictions are fatal.
set -euo pipefail
train="${1:?training TSV}"
words="${2:?OOV words}"
out="${3:?prediction TSV}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
phonetisaurus-align --input="$train" --ofile="$work/aligned" --seq1_del=false --grow=true
ngramsymbols < "$work/aligned" > "$work/symbols"
farcompilestrings --symbols="$work/symbols" --keep_symbols "$work/aligned" "$work/train.far"
ngramcount --order=6 "$work/train.far" "$work/counts"
ngrammake --method=kneser_ney "$work/counts" "$work/model"
ngramprint --ARPA "$work/model" "$work/model.arpa"
phonetisaurus-arpa2wfst --lm="$work/model.arpa" --ofile="$work/model.fst"
phonetisaurus-g2pfst --model="$work/model.fst" --wordlist="$words" --print_scores=false > "$out"
test -s "$out"
# Keep the model beside the build-time lexicon for new corpus and audit spellings.
cp "$work/model.fst" "$(dirname "$out")/english.fst"
