#!/usr/bin/env bash
# Run from a Phase 1 Python environment on Apple Silicon.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
work="$root/ModelTraining/artifacts/text-tagger/english"
panel="${1:?Path to the complete Phase 1 panel directory}"
export PATH="$work/fst/bin:$PATH"
python3.15 "$here/toolchain.py"
python "$here/lexicon.py"
python "$here/corpus.py" "$panel"
python "$here/pronunciations.py"
python "$here/generate.py" "$panel"
"$here/../verify_licenses.sh"
python "$here/diagnose.py" "$panel"
