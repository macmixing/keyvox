#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
RESOURCE_PATH="$(<"$SCRIPT_DIR/resource-path.txt")"
OUT_DIR="$REPO_ROOT/$RESOURCE_PATH"
LOCK_FILE="$OUT_DIR/sources.lock.json"
TMP_DIR="$(mktemp -d)"

cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

CMUDICT_COMMIT="74790861f652b15e4ac49015a90074ad62a27690"
SCOWL_COMMIT="9829d649f007932ce672a1e8e13678a48be20d55"
CMUDICT_URL="https://raw.githubusercontent.com/cmusphinx/cmudict/$CMUDICT_COMMIT/cmudict.dict"
SCOWL_ARCHIVE_URL="https://codeload.github.com/en-wl/wordlist/tar.gz/$SCOWL_COMMIT"
# The common words come from the last SCOWL 1 release. Its size levels rank words by how common
# they are, down to a level far smaller than the smallest word list SCOWL 2 can export.
SCOWL1_COMMIT="5ef55f9c42730ebe4394a78b77855468a6f15dd2"
SCOWL1_ARCHIVE_URL="https://downloads.sourceforge.net/wordlist/scowl-2020.12.07.tar.gz"
SCOWL1_ARCHIVE_SHA="5587667caa20c4891390c2d42dbb4d5c4c3f41bee77af1457ece3ba23fb859cc"
COMMON_SIZE=10
# The largest level whose words people still write. The next one holds mostly rare and obsolete words.
OTHER_MAX_SIZE=80
# The largest level whose words are in everyday use, so that speech engines write them right.
KNOWN_MAX_SIZE=50

LEXICON_TARGET_ROWS=240000
LEXICON_MIN_ROWS=235000
LEXICON_MAX_ROWS=450000
COMMON_MIN_ROWS=3500
COMMON_MAX_ROWS=4500
OTHER_MIN_ROWS=14000
OTHER_MAX_ROWS=18000
KNOWN_MIN_ROWS=23000
KNOWN_MAX_ROWS=27000
LETTER_SOUND_MIN_ROWS=15000
LETTER_SOUND_MAX_ROWS=23000

SCOWL_SIZE="${SCOWL_SIZE:-95}"
SCOWL_SPELLINGS="${SCOWL_SPELLINGS:-A}"
SCOWL_VARIANT_LEVEL="${SCOWL_VARIANT_LEVEL:-2}"
QUALITY_HIT_RATE_MIN=90

ensure_allowed_url() {
  local url="$1"
  case "$url" in
    https://raw.githubusercontent.com/cmusphinx/cmudict/*) ;;
    https://codeload.github.com/en-wl/wordlist/tar.gz/*) ;;
    https://downloads.sourceforge.net/wordlist/scowl-*) ;;
    *)
      echo "Disallowed source URL: $url" >&2
      exit 1
      ;;
  esac
}

compute_sha() {
  local file="$1"
  shasum -a 256 "$file" | awk '{print $1}'
}

mkdir -p "$OUT_DIR"

echo "Fetching pinned sources..."
ensure_allowed_url "$CMUDICT_URL"
ensure_allowed_url "$SCOWL_ARCHIVE_URL"
ensure_allowed_url "$SCOWL1_ARCHIVE_URL"
curl -fsSL "$CMUDICT_URL" -o "$TMP_DIR/cmudict.dict"
curl -fsSL "$SCOWL_ARCHIVE_URL" -o "$TMP_DIR/scowl.tar.gz"
curl -fsSL "$SCOWL1_ARCHIVE_URL" -o "$TMP_DIR/scowl1.tar.gz"

CMUDICT_SOURCE_SHA="$(compute_sha "$TMP_DIR/cmudict.dict")"
SCOWL_SOURCE_SHA="$(compute_sha "$TMP_DIR/scowl.tar.gz")"
if [[ "$(compute_sha "$TMP_DIR/scowl1.tar.gz")" != "$SCOWL1_ARCHIVE_SHA" ]]; then
  echo "The SCOWL 1 archive does not match its pinned SHA-256." >&2
  exit 1
fi

echo "Extracting CMUdict base pronunciations..."
awk '
  BEGIN { OFS="\t" }
  /^;;;|^#/ { next }
  {
    raw=$1
    gsub(/\([0-9]+\)$/, "", raw)
    word=tolower(raw)
    if (word ~ /[^a-z]/) next

    sig=""
    for (i=2; i<=NF; i++) {
      p=$i
      gsub(/[0-9]/, "", p)
      if (sig == "") sig=p
      else sig=sig"-"p
    }

    if (sig != "" && !seen[word]++) {
      print word, sig
    }
  }
' "$TMP_DIR/cmudict.dict" > "$TMP_DIR/cmudict-lexicon.tsv"

echo "Preparing SCOWL word list..."
tar -xzf "$TMP_DIR/scowl.tar.gz" -C "$TMP_DIR"
SCOWL_DIR="$(find "$TMP_DIR" -maxdepth 1 -type d -name 'wordlist-*' | head -n 1)"
if [[ -z "$SCOWL_DIR" ]]; then
  echo "Unable to locate extracted SCOWL directory." >&2
  exit 1
fi

(
  cd "$SCOWL_DIR"
  make >/dev/null
  ./scowl --db scowl.db word-list "$SCOWL_SIZE" "$SCOWL_SPELLINGS" "$SCOWL_VARIANT_LEVEL" --deaccent \
    > "$TMP_DIR/scowl-words.raw.txt"
)

awk '
  {
    w=tolower($0)
    gsub(/[^a-z]/, "", w)
    if (w == "") next
    if (length(w) < 2 || length(w) > 24) next
    if (!seen[w]++) print w
  }
' "$TMP_DIR/scowl-words.raw.txt" > "$TMP_DIR/scowl-words.txt"

echo "Training/applying G2P for OOV words..."
if ! command -v phonetisaurus-train >/dev/null 2>&1 && \
   ! command -v phonetisaurus-apply >/dev/null 2>&1 && \
   ! command -v phonetisaurus >/dev/null 2>&1; then
  QUALITY_HIT_RATE_MIN=80
  echo "Phonetisaurus unavailable: using fallback G2P and relaxed hit-rate gate (${QUALITY_HIT_RATE_MIN}%)."
fi

"$SCRIPT_DIR/train_g2p.sh" \
  --cmudict "$TMP_DIR/cmudict.dict" \
  --word-list "$TMP_DIR/scowl-words.txt" \
  --output "$TMP_DIR/oov-lexicon.tsv"

echo "Merging base + OOV pronunciations..."
cat "$TMP_DIR/cmudict-lexicon.tsv" "$TMP_DIR/oov-lexicon.tsv" \
  | awk -F'\t' '
    BEGIN { OFS="\t" }
    NF < 2 { next }
    {
      word=$1
      sig=$2
      gsub(/[[:space:]]+$/, "", word)
      gsub(/[[:space:]]+$/, "", sig)
      if (word == "" || sig == "") next
      if (!seen[word]++) print word, sig
    }
  ' \
  | LC_ALL=C sort -t$'\t' -k1,1 \
  > "$TMP_DIR/lexicon-v1.tsv"

echo "Building common-word guard list..."
mkdir -p "$TMP_DIR/scowl1"
tar -xzf "$TMP_DIR/scowl1.tar.gz" -C "$TMP_DIR/scowl1" --strip-components 1
LC_ALL=C awk '
  {
    w=tolower($0)
    if (w !~ /^[a-z]+$/) next
    if (length(w) < 2 || length(w) > 24) next
    if (!seen[w]++) print w
  }
' "$TMP_DIR/scowl1/final/english-words.$COMMON_SIZE" \
  "$TMP_DIR/scowl1/final/american-words.$COMMON_SIZE" \
  | LC_ALL=C sort > "$TMP_DIR/common-words-v1.txt"

# The words of the files after the first one that the first one lacks.
words_missing_from() {
  LC_ALL=C awk '
    FILENAME == ARGV[1] { seen[$0]=1; next }
    {
      w=tolower($0)
      if (w !~ /^[a-z]+$/) next
      if (length(w) < 2 || length(w) > 24) next
      if (!seen[w]++) print w
    }
  ' "$@" | LC_ALL=C sort
}

echo "Listing the words the lexicon lacks..."
OTHER_SOURCES=()
KNOWN_SOURCES=()
for list in "$TMP_DIR"/scowl1/final/*-words.* "$TMP_DIR"/scowl1/final/*-upper.* \
  "$TMP_DIR"/scowl1/final/*-proper-names.*; do
  if (( ${list##*.} <= OTHER_MAX_SIZE )); then OTHER_SOURCES+=("$list"); fi
  if (( ${list##*.} <= KNOWN_MAX_SIZE )); then KNOWN_SOURCES+=("$list"); fi
done
cut -f1 "$TMP_DIR/lexicon-v1.tsv" > "$TMP_DIR/lexicon-words.txt"
words_missing_from "$TMP_DIR/lexicon-words.txt" "${OTHER_SOURCES[@]}" > "$TMP_DIR/other-words-v1.txt"

echo "Listing the everyday words without phonemes..."
awk -F'\t' '$2 ~ /-/ { print $1 }' "$TMP_DIR/lexicon-v1.tsv" > "$TMP_DIR/pronounced-words.txt"
words_missing_from /dev/null "${KNOWN_SOURCES[@]}" > "$TMP_DIR/everyday-words.txt"
words_missing_from "$TMP_DIR/pronounced-words.txt" "$TMP_DIR/everyday-words.txt" > "$TMP_DIR/known-words-v1.txt"

ENGLISH_EXCLUSIONS="$(python3 -B "$SCRIPT_DIR/filter_words.py" \
  "$TMP_DIR" "$TMP_DIR/scowl-words.raw.txt" "$SCOWL_DIR/scowl.db")"
LEXICON_ROWS="$(wc -l < "$TMP_DIR/lexicon-v1.tsv" | tr -d ' ')"
COMMON_ROWS="$(wc -l < "$TMP_DIR/common-words-v1.txt" | tr -d ' ')"
HASHED_ROWS="$(wc -l < "$TMP_DIR/hashed-words-v1.tsv" | tr -d ' ')"
OTHER_ROWS="$(wc -l < "$TMP_DIR/other-words-v1.txt" | tr -d ' ')"
KNOWN_ROWS="$(wc -l < "$TMP_DIR/known-words-v1.txt" | tr -d ' ')"

if (( LEXICON_ROWS < LEXICON_MIN_ROWS || LEXICON_ROWS > LEXICON_MAX_ROWS )); then
  echo "lexicon-v1.tsv row count ($LEXICON_ROWS) out of range [$LEXICON_MIN_ROWS, $LEXICON_MAX_ROWS]." >&2
  exit 1
fi

if (( COMMON_ROWS < COMMON_MIN_ROWS || COMMON_ROWS > COMMON_MAX_ROWS )); then
  echo "common-words-v1.txt row count ($COMMON_ROWS) out of range [$COMMON_MIN_ROWS, $COMMON_MAX_ROWS]." >&2
  exit 1
fi

if (( OTHER_ROWS < OTHER_MIN_ROWS || OTHER_ROWS > OTHER_MAX_ROWS )); then
  echo "other-words-v1.txt row count ($OTHER_ROWS) out of range [$OTHER_MIN_ROWS, $OTHER_MAX_ROWS]." >&2
  exit 1
fi

if (( KNOWN_ROWS < KNOWN_MIN_ROWS || KNOWN_ROWS > KNOWN_MAX_ROWS )); then
  echo "known-words-v1.txt row count ($KNOWN_ROWS) out of range [$KNOWN_MIN_ROWS, $KNOWN_MAX_ROWS]." >&2
  exit 1
fi

echo "Learning the letter-to-sound rules..."
python3 -B "$SCRIPT_DIR/train_letter_sounds.py" "$TMP_DIR/letter-sounds-v1.tsv" \
  --lexicon "$TMP_DIR/lexicon-v1.tsv" --hashed-words "$TMP_DIR/hashed-words-v1.tsv"
LETTER_SOUND_ROWS="$(wc -l < "$TMP_DIR/letter-sounds-v1.tsv" | tr -d ' ')"

cp "$TMP_DIR/lexicon-v1.tsv" "$TMP_DIR/common-words-v1.txt" "$TMP_DIR/other-words-v1.txt" \
  "$TMP_DIR/known-words-v1.txt" "$TMP_DIR/hashed-words-v1.tsv" "$TMP_DIR/letter-sounds-v1.tsv" "$OUT_DIR/"
LEXICON_SHA="$(compute_sha "$OUT_DIR/lexicon-v1.tsv")"
COMMON_SHA="$(compute_sha "$OUT_DIR/common-words-v1.txt")"
OTHER_SHA="$(compute_sha "$OUT_DIR/other-words-v1.txt")"
KNOWN_SHA="$(compute_sha "$OUT_DIR/known-words-v1.txt")"
HASHED_SHA="$(compute_sha "$OUT_DIR/hashed-words-v1.tsv")"
LETTER_SOUND_SHA="$(compute_sha "$OUT_DIR/letter-sounds-v1.tsv")"
GENERATED_AT="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

cat > "$LOCK_FILE" <<EOF
{
  "version": 1,
  "generated_at": "$GENERATED_AT",
  "targets": {
    "lexicon_target_rows": $LEXICON_TARGET_ROWS,
    "lexicon_row_range": [$LEXICON_MIN_ROWS, $LEXICON_MAX_ROWS],
    "common_word_row_range": [$COMMON_MIN_ROWS, $COMMON_MAX_ROWS],
    "other_word_row_range": [$OTHER_MIN_ROWS, $OTHER_MAX_ROWS],
    "known_word_row_range": [$KNOWN_MIN_ROWS, $KNOWN_MAX_ROWS],
    "letter_sound_row_range": [$LETTER_SOUND_MIN_ROWS, $LETTER_SOUND_MAX_ROWS]
  },
  "sources": [
    {
      "id": "cmudict",
      "url": "$CMUDICT_URL",
      "revision": "$CMUDICT_COMMIT",
      "license": "BSD-2-Clause",
      "sha256": "$CMUDICT_SOURCE_SHA"
    },
    {
      "id": "scowl",
      "url": "$SCOWL_ARCHIVE_URL",
      "revision": "$SCOWL_COMMIT",
      "license": "MIT-like (SCOWL Copyright)",
      "sha256": "$SCOWL_SOURCE_SHA"
    },
    {
      "id": "scowl-1",
      "url": "$SCOWL1_ARCHIVE_URL",
      "revision": "$SCOWL1_COMMIT",
      "license": "MIT-like (SCOWL Copyright)",
      "sha256": "$SCOWL1_ARCHIVE_SHA"
    }
  ],
  "english_exclusions": $ENGLISH_EXCLUSIONS,
  "optional_regeneration_tools": [
    {
      "id": "phonetisaurus",
      "url": "https://github.com/AdolfVonKleist/Phonetisaurus",
      "revision": "build-time-tool",
      "license": "BSD-3-Clause",
      "sha256": "n/a"
    },
    {
      "id": "openfst",
      "url": "https://openfst.org",
      "revision": "build-time-tool",
      "license": "Apache-2.0",
      "sha256": "n/a"
    }
  ],
  "artifacts": [
    {
      "path": "$RESOURCE_PATH/lexicon-v1.tsv",
      "rows": $LEXICON_ROWS,
      "sha256": "$LEXICON_SHA"
    },
    {
      "path": "$RESOURCE_PATH/common-words-v1.txt",
      "rows": $COMMON_ROWS,
      "sha256": "$COMMON_SHA"
    },
    {
      "path": "$RESOURCE_PATH/hashed-words-v1.tsv",
      "rows": $HASHED_ROWS,
      "sha256": "$HASHED_SHA"
    },
    {
      "path": "$RESOURCE_PATH/other-words-v1.txt",
      "rows": $OTHER_ROWS,
      "sha256": "$OTHER_SHA"
    },
    {
      "path": "$RESOURCE_PATH/known-words-v1.txt",
      "rows": $KNOWN_ROWS,
      "sha256": "$KNOWN_SHA"
    },
    {
      "path": "$RESOURCE_PATH/letter-sounds-v1.tsv",
      "rows": $LETTER_SOUND_ROWS,
      "sha256": "$LETTER_SOUND_SHA"
    }
  ]
}
EOF

echo "Running license/source policy checks..."
"$SCRIPT_DIR/verify_licenses.sh"

echo "Running quality gates..."
HIT_RATE_MIN="$QUALITY_HIT_RATE_MIN" \
  "$SCRIPT_DIR/benchmarks/run_quality_gates.sh" --repo-root "$REPO_ROOT"

cat <<MSG
Regenerated pronunciation resources:
- $OUT_DIR/lexicon-v1.tsv
- $OUT_DIR/common-words-v1.txt
- $OUT_DIR/hashed-words-v1.tsv
- $OUT_DIR/other-words-v1.txt
- $OUT_DIR/known-words-v1.txt
- $OUT_DIR/letter-sounds-v1.tsv
- $LOCK_FILE

Targets:
- lexicon-v1.tsv rows: $LEXICON_ROWS (target: $LEXICON_TARGET_ROWS, range: $LEXICON_MIN_ROWS-$LEXICON_MAX_ROWS)
- common-words-v1.txt rows: $COMMON_ROWS (range: $COMMON_MIN_ROWS-$COMMON_MAX_ROWS)
- other-words-v1.txt rows: $OTHER_ROWS (range: $OTHER_MIN_ROWS-$OTHER_MAX_ROWS)
- known-words-v1.txt rows: $KNOWN_ROWS (range: $KNOWN_MIN_ROWS-$KNOWN_MAX_ROWS)
- letter-sounds-v1.tsv rows: $LETTER_SOUND_ROWS (range: $LETTER_SOUND_MIN_ROWS-$LETTER_SOUND_MAX_ROWS)
MSG
