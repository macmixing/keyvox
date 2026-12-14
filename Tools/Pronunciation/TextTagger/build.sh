#!/usr/bin/env bash
# Run from a Phase 1 Python environment on Apple Silicon.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
panel="${1:?Path to the complete Phase 1 panel directory}"
python "$here/pins.py"
python "$here/corpus.py" "$panel"
"$here/../verify_licenses.sh"
