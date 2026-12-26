#!/usr/bin/env bash
# Runs the tests of every package under Packages/ that has any, so a new package is covered as soon
# as it has tests. The optimized packages run beside the others, and each side shares one build
# folder, so what its packages have in common is built once. Every package runs even after one
# fails, and the failures are listed at the end.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRATCH_PATH="${1:-/tmp/keyvox-package-tests}"

# These search whole dictionaries, which unoptimized Swift does many times slower.
OPTIMIZED_PACKAGES=(KeyVoxLinguistics KeyVoxPredictiveKeyboard)
# Its coverage is checked by check_keyvoxcore_coverage.sh.
COVERAGE_PACKAGE="KeyVoxCore"

is_optimized() {
  local optimized
  for optimized in "${OPTIMIZED_PACKAGES[@]}"; do
    [[ "$1" != "$optimized" ]] || return 0
  done
  return 1
}

# run_packages <side> <package>...
run_packages() {
  local side="$1" package arguments log started status
  shift
  for package in "$@"; do
    arguments=(--package-path "$REPO_ROOT/Packages/$package" --scratch-path "$SCRATCH_PATH/$side")
    if [[ "$side" == optimized ]]; then
      arguments+=(--configuration release -Xswiftc -enable-testing)
    elif [[ "$package" == "$COVERAGE_PACKAGE" ]]; then
      arguments+=(--enable-code-coverage)
    fi

    log="$results_path/$package.log"
    started=$SECONDS
    echo "::group::$package" > "$log"
    swift test "${arguments[@]}" >> "$log" 2>&1
    status=$?
    echo "::endgroup::" >> "$log"
    echo "$((SECONDS - started))s $package" >> "$results_path/timings"
    if [[ $status -ne 0 ]]; then
      echo "$package" >> "$results_path/failed"
      echo "::error::$package tests failed" >> "$log"
    fi
    # One package's output at a time.
    lockf -k "$results_path/output.lock" cat "$log"

    if [[ "$package" == "$COVERAGE_PACKAGE" && -n "${GITHUB_OUTPUT:-}" ]]; then
      echo "coverage_path=$(swift test "${arguments[@]}" --show-codecov-path)" >> "$GITHUB_OUTPUT"
    fi
  done
}

results_path="$(mktemp -d)"
trap 'rm -rf "$results_path"' EXIT

standard_packages=()
for tests_path in "$REPO_ROOT"/Packages/*/Tests; do
  package="$(basename "$(dirname "$tests_path")")"
  is_optimized "$package" || standard_packages+=("$package")
done

run_packages optimized "${OPTIMIZED_PACKAGES[@]}" &
run_packages standard "${standard_packages[@]}" &
wait

cat "$results_path/timings"

if [[ -s "$results_path/failed" ]]; then
  echo "error: failed packages: $(tr '\n' ' ' < "$results_path/failed")" >&2
  exit 1
fi
