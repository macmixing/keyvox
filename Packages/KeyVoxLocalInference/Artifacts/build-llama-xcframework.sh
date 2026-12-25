#!/bin/bash
#
# Rebuilds the Apple silicon Mac part of the vendored llama.xcframework from the pinned llama.cpp
# release source with exact-small-batches.patch applied. Every other part stays the official release's.
#
# Usage: build-llama-xcframework.sh <work-directory>
# The finished Mac framework replaces the one in Artifacts/llama.xcframework next to this script.

set -euo pipefail

LLAMA_TAG=b9093
LLAMA_COMMIT=1e5ad35d560b90a8ac447d149c8f8447ae1fcaa0
RELEASE_SHA256=ef41d89b96bf878a5f908b0b859685f642ba502c3398a1da61c39a50b7580833

script_dir="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "${1:?usage: $0 <work-directory>}"
work_dir="$(cd "$1" && pwd -P)"
source_dir="${work_dir}/llama.cpp"
official="${work_dir}/official/build-apple/llama.xcframework"
vendored="${script_dir}/llama.xcframework"
mac_slice=macos-arm64_x86_64

fail() {
    echo "error: $1" >&2
    exit 1
}

# The compiler flags below hold the path, and CMake splits them at spaces.
[[ "${work_dir}" != *[[:space:]]* ]] || fail "the work directory's path must not contain spaces"

release_zip="${work_dir}/llama-${LLAMA_TAG}-xcframework.zip"
curl -fsSL -o "${release_zip}" \
    "https://github.com/ggml-org/llama.cpp/releases/download/${LLAMA_TAG}/llama-${LLAMA_TAG}-xcframework.zip"
echo "${RELEASE_SHA256}  ${release_zip}" | shasum -a 256 -c - >/dev/null || fail "the release download has changed"
rm -rf "${work_dir}/official"
unzip -q "${release_zip}" -d "${work_dir}/official"

for slice in ios-arm64 ios-arm64_x86_64-simulator; do
    diff -r "${official}/${slice}/llama.framework" "${vendored}/${slice}/llama.framework" \
        || fail "the vendored ${slice} framework is not the official one"
done

rm -rf "${source_dir}"
git clone --quiet --depth 1 --branch "${LLAMA_TAG}" https://github.com/ggml-org/llama.cpp.git "${source_dir}"
[[ "$(git -C "${source_dir}" rev-parse HEAD)" == "${LLAMA_COMMIT}" ]] \
    || fail "${LLAMA_TAG} no longer points at ${LLAMA_COMMIT}"
git -C "${source_dir}" apply "${script_dir}/exact-small-batches.patch" \
    || fail "exact-small-batches.patch does not apply to ${LLAMA_TAG}"
cd "${source_dir}"

# The options and the library combining step come from the release script unchanged. The function
# runs up to the next top-level block, since its heredocs hold column-zero braces.
eval "$(sed -n '/^IOS_MIN_OS_VERSION=/,/^check_required_tool() {/{/^check_required_tool/!p;}' build-xcframework.sh)"
eval "$(sed -n '/^combine_static_libraries() {/,/^echo "Building for iOS simulator/{/^echo "Building/!p;}' build-xcframework.sh)"

# Matches the release script's Mac build, with the build machine's path left out of the binary.
cmake -B build-macos -G Xcode \
    "${COMMON_CMAKE_ARGS[@]}" \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="${MACOS_MIN_OS_VERSION}" \
    -DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
    -DCMAKE_C_FLAGS="${COMMON_C_FLAGS} -ffile-prefix-map=${source_dir}=llama.cpp" \
    -DCMAKE_CXX_FLAGS="${COMMON_CXX_FLAGS} -ffile-prefix-map=${source_dir}=llama.cpp" \
    -DLLAMA_OPENSSL=OFF \
    -S .
cmake --build build-macos --config Release -- -quiet

mkdir -p build-macos/framework/llama.framework/Versions/A
combine_static_libraries "build-macos" "Release" "macos" "false"

finished="${work_dir}/${mac_slice}"
binary="${finished}/llama.framework/Versions/A/llama"
rm -rf "${finished}"
mkdir -p "${finished}/dSYMs"
ditto "${official}/${mac_slice}/llama.framework" "${finished}/llama.framework"
lipo "${binary}" -thin x86_64 -output "${work_dir}/llama-x86_64"
lipo build-macos/framework/llama.framework/Versions/A/llama -thin arm64 -output "${work_dir}/llama-arm64"
lipo -create "${work_dir}/llama-x86_64" "${work_dir}/llama-arm64" -output "${binary}"
if strings -a - "${binary}" | grep -F "${work_dir}"; then
    fail "the Mac library contains the build path"
fi

# Function names only, like the vendored symbols of the other parts. The relocation notes hold
# nothing but the build path.
dsym="${finished}/dSYMs/macos-llama.framework.dSYM"
xcrun dsymutil "${binary}" -o "${dsym}"
rm -rf "${dsym}/Contents/Resources/Relocations"

rm -rf "${vendored:?}/${mac_slice}"
ditto "${finished}" "${vendored}/${mac_slice}"
