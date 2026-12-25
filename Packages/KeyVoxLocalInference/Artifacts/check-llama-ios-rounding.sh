#!/bin/bash
#
# Runs LlamaMatrixRoundingTests against the vendored iPhone binary on an Apple silicon Mac. The tests
# run in a copy of the package whose Mac binary is the iPhone one, marked as built for macOS.
#
# Usage: check-llama-ios-rounding.sh <work-directory>

set -euo pipefail

package_dir="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "${1:?usage: $0 <work-directory>}"
check_dir="$(cd "$1" && pwd -P)/rounding-check"
copy="${check_dir}/Packages/KeyVoxLocalInference"
iphone_binary="${package_dir}/Artifacts/llama.xcframework/ios-arm64/llama.framework/llama"

# The tests skip a binary without the patch.
if ! xcrun nm -gU "${iphone_binary}" | grep ggml_backend_cpu_set_exact_small_batches >/dev/null; then
    echo "error: the vendored iPhone binary is not built from the patched source" >&2
    exit 1
fi

rm -rf "${check_dir}"
mkdir -p "${copy}/Artifacts"
for package in "${package_dir}"/../*/; do
    name="$(basename "${package}")"
    [[ "${name}" == KeyVoxLocalInference ]] || ln -s "$(cd "${package}" && pwd)" "${check_dir}/Packages/${name}"
done
cp -R "${package_dir}/Package.swift" "${package_dir}/Sources" "${package_dir}/Tests" "${copy}/"
ditto "${package_dir}/Artifacts/llama.xcframework" "${copy}/Artifacts/llama.xcframework"

framework="${copy}/Artifacts/llama.xcframework/macos-arm64_x86_64/llama.framework"
xcrun vtool -set-build-version macos 13.3 13.3 -replace \
    -output "${framework}/Versions/A/llama" "${iphone_binary}"
xcrun install_name_tool -id @rpath/llama.framework/Versions/Current/llama "${framework}/Versions/A/llama"
codesign --force --sign - "${framework}/Versions/A/llama"

cd "${copy}"
xcrun swift test --scratch-path "${check_dir}/build" --filter LlamaMatrixRoundingTests
