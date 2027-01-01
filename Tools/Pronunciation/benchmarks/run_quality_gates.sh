#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo-root)
      REPO_ROOT="${2:-}"
      shift 2
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

RESOURCE_DIR="$REPO_ROOT/$(<"$SCRIPT_DIR/../resource-path.txt")"
LEXICON_FILE="$RESOURCE_DIR/lexicon-v1.tsv"
COMMON_FILE="$RESOURCE_DIR/common-words-v1.txt"
OTHER_FILE="$RESOURCE_DIR/other-words-v1.txt"
KNOWN_FILE="$RESOURCE_DIR/known-words-v1.txt"
LETTER_SOUND_FILE="$RESOURCE_DIR/letter-sounds-v1.tsv"
HIT_RATE_MIN="${HIT_RATE_MIN:-90}"

if [[ ! -f "$LEXICON_FILE" || ! -f "$COMMON_FILE" || ! -f "$OTHER_FILE" || ! -f "$KNOWN_FILE" || \
  ! -f "$LETTER_SOUND_FILE" ]]; then
  echo "Missing pronunciation resources. Run build_lexicon.sh first." >&2
  exit 1
fi

LEXICON_ROWS="$(wc -l < "$LEXICON_FILE" | tr -d ' ')"
COMMON_ROWS="$(wc -l < "$COMMON_FILE" | tr -d ' ')"
OTHER_ROWS="$(wc -l < "$OTHER_FILE" | tr -d ' ')"
KNOWN_ROWS="$(wc -l < "$KNOWN_FILE" | tr -d ' ')"
LETTER_SOUND_ROWS="$(wc -l < "$LETTER_SOUND_FILE" | tr -d ' ')"

if (( LEXICON_ROWS < 240000 || LEXICON_ROWS > 450000 )); then
  echo "lexicon-v1.tsv rows out of range: $LEXICON_ROWS (expected 240000-450000)" >&2
  exit 1
fi

if (( COMMON_ROWS < 3500 || COMMON_ROWS > 4500 )); then
  echo "common-words-v1.txt rows out of range: $COMMON_ROWS (expected 3500-4500)" >&2
  exit 1
fi

if (( OTHER_ROWS < 14000 || OTHER_ROWS > 18000 )); then
  echo "other-words-v1.txt rows out of range: $OTHER_ROWS (expected 14000-18000)" >&2
  exit 1
fi

if (( KNOWN_ROWS < 23000 || KNOWN_ROWS > 27000 )); then
  echo "known-words-v1.txt rows out of range: $KNOWN_ROWS (expected 23000-27000)" >&2
  exit 1
fi

if (( LETTER_SOUND_ROWS < 15000 || LETTER_SOUND_ROWS > 23000 )); then
  echo "letter-sounds-v1.tsv rows out of range: $LETTER_SOUND_ROWS (expected 15000-23000)" >&2
  exit 1
fi

TMP_BIN="$(mktemp "$REPO_ROOT/.tmp.pronunciation-bench.XXXXXX")"
trap 'rm -f "$TMP_BIN"' EXIT

xcrun swiftc -O -module-cache-path /tmp/swift-module-cache \
  "$SCRIPT_DIR/evaluate_matcher.swift" \
  "$SCRIPT_DIR/evaluate/EvaluateMatcherCore.swift" \
  "$SCRIPT_DIR/evaluate/EvaluateBenchmarkIO.swift" \
  "$SCRIPT_DIR/evaluate/EvaluateBenchmarkRunner.swift" \
  -o "$TMP_BIN"

METRICS_OUTPUT="$("$TMP_BIN" --repo-root "$REPO_ROOT")"
echo "$METRICS_OUTPUT"

coverage="$(echo "$METRICS_OUTPUT" | awk -F= '/^COVERAGE=/{print $2}')"
hit_rate="$(echo "$METRICS_OUTPUT" | awk -F= '/^HIT_RATE=/{print $2}')"
false_positive_rate="$(echo "$METRICS_OUTPUT" | awk -F= '/^FALSE_POSITIVE_RATE=/{print $2}')"
latency_ms="$(echo "$METRICS_OUTPUT" | awk -F= '/^MEDIAN_LATENCY_MS=/{print $2}')"

if [[ -z "$coverage" || -z "$hit_rate" || -z "$false_positive_rate" || -z "$latency_ms" ]]; then
  echo "Failed to parse quality metrics output." >&2
  exit 1
fi

awk -v value="$coverage" 'BEGIN { if (value + 0 < 95.0) exit 1 }' || {
  echo "Coverage gate failed: $coverage% < 95%" >&2
  exit 1
}

awk -v value="$hit_rate" -v min="$HIT_RATE_MIN" 'BEGIN { if (value + 0 < min + 0) exit 1 }' || {
  echo "Hit-rate gate failed: $hit_rate% < ${HIT_RATE_MIN}%" >&2
  exit 1
}

awk -v value="$false_positive_rate" 'BEGIN { if (value + 0 > 1.0) exit 1 }' || {
  echo "False-positive gate failed: $false_positive_rate% > 1%" >&2
  exit 1
}

awk -v value="$latency_ms" 'BEGIN { if (value + 0 > 10.0) exit 1 }' || {
  echo "Latency gate failed: $latency_ms ms > 10 ms" >&2
  exit 1
}

echo "Quality gates passed."
