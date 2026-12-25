#!/bin/bash
#
# Rebuilds the arm64 device binaries of the vendored llama.xcframework from the pinned llama.cpp
# release source and the patches in llama-patches: the iPhone and iPad binary, and the arm64 half
# of the macOS one. The simulator binary and the Intel half of the macOS one are left as they are.
#
# Both are configured for one architecture at a time, with the instruction set of the oldest
# supported iPhone. The upstream release script configures arm64 and x86_64 together for macOS,
# which leaves ggml unable to tell the architecture, so it compiles portable C kernels.
#
# Usage: build-llama-arm64.sh <work-directory>

set -euo pipefail

LLAMA_TAG=b9093
LLAMA_COMMIT=1e5ad35d560b90a8ac447d149c8f8447ae1fcaa0
IOS_MIN_OS_VERSION=16.4
MACOS_MIN_OS_VERSION=13.3

script_dir="$(cd "$(dirname "$0")" && pwd)"
framework="${script_dir}/llama.xcframework"
mkdir -p "${1:?usage: $0 <work-directory>}"
work_dir="$(cd "$1" && pwd)"
source_dir="${work_dir}/llama.cpp"

rm -rf "${source_dir}"
git -c advice.detachedHead=false clone --quiet --depth 1 --branch "${LLAMA_TAG}" https://github.com/ggml-org/llama.cpp.git "${source_dir}"
if [[ "$(git -C "${source_dir}" rev-parse HEAD)" != "${LLAMA_COMMIT}" ]]; then
    echo "error: ${LLAMA_TAG} no longer points at ${LLAMA_COMMIT}" >&2
    exit 1
fi
cd "${source_dir}"
git apply "${script_dir}"/llama-patches/*.patch

# Keeps the work directory out of the binaries.
COMMON_FLAGS="-Wno-macro-redefined -Wno-shorten-64-to-32 -Wno-unused-command-line-argument -ffile-prefix-map=${source_dir}=."

# Builds one arm64 dylib at <build-dir>/llama with the release script's options.
# build <build-dir> <sdk> <system-name> <target-triple> <min-os-version> <install-name>
build() {
    local build_dir="$1" sdk="$2" system_name="$3" triple="$4" min_os_version="$5" install_name="$6"

    cmake -B "${build_dir}" -G "Unix Makefiles" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_SYSTEM_NAME="${system_name}" \
        -DCMAKE_OSX_SYSROOT="$(xcrun --sdk "${sdk}" --show-sdk-path)" \
        -DCMAKE_OSX_ARCHITECTURES=arm64 \
        -DCMAKE_OSX_DEPLOYMENT_TARGET="${min_os_version}" \
        -DCMAKE_C_FLAGS="${COMMON_FLAGS}" \
        -DCMAKE_CXX_FLAGS="${COMMON_FLAGS}" \
        -DBUILD_SHARED_LIBS=OFF \
        -DLLAMA_BUILD_COMMON=OFF \
        -DLLAMA_BUILD_EXAMPLES=OFF \
        -DLLAMA_BUILD_TOOLS=OFF \
        -DLLAMA_BUILD_TESTS=OFF \
        -DLLAMA_BUILD_SERVER=OFF \
        -DLLAMA_OPENSSL=OFF \
        -DGGML_CCACHE=OFF \
        -DGGML_METAL=ON \
        -DGGML_METAL_EMBED_LIBRARY=ON \
        -DGGML_METAL_USE_BF16=ON \
        -DGGML_BLAS_DEFAULT=ON \
        -DGGML_NATIVE=OFF \
        -DGGML_OPENMP=OFF \
        -DGGML_CPU_ARM_ARCH=armv8-a \
        -S .
    cmake --build "${build_dir}" --target llama \
        --parallel "${CMAKE_BUILD_PARALLEL_LEVEL:-$(sysctl -n hw.ncpu)}"

    local libraries=() library
    for library in src/libllama.a ggml/src/libggml.a ggml/src/libggml-base.a ggml/src/libggml-cpu.a \
        ggml/src/ggml-metal/libggml-metal.a ggml/src/ggml-blas/libggml-blas.a; do
        libraries+=("-Wl,-force_load,${build_dir}/${library}")
    done
    xcrun --sdk "${sdk}" clang++ -dynamiclib -target "${triple}" \
        "${libraries[@]}" \
        -framework Foundation -framework Metal -framework Accelerate \
        -install_name "${install_name}" \
        -o "${build_dir}/llama"
}

# Replaces one binary in the framework and regenerates its symbol file.
# install <new-binary> <framework-binary> <dsym>
install() {
    cp "$1" "$2"
    rm -rf "$3"
    xcrun dsymutil "$2" -o "$3"
}

build build-ios iphoneos iOS "arm64-apple-ios${IOS_MIN_OS_VERSION}" "${IOS_MIN_OS_VERSION}" \
    @rpath/llama.framework/llama
# The release script gives the device binary its minimum OS version as the SDK version too.
xcrun vtool -set-build-version ios "${IOS_MIN_OS_VERSION}" "${IOS_MIN_OS_VERSION}" -replace \
    -output build-ios/llama build-ios/llama
install build-ios/llama "${framework}/ios-arm64/llama.framework/llama" \
    "${framework}/ios-arm64/dSYMs/ios-arm64-llama.framework.dSYM"

build build-macos macosx Darwin "arm64-apple-macos${MACOS_MIN_OS_VERSION}" "${MACOS_MIN_OS_VERSION}" \
    @rpath/llama.framework/Versions/Current/llama
macos_binary="${framework}/macos-arm64_x86_64/llama.framework/Versions/A/llama"
xcrun lipo "${macos_binary}" -replace arm64 build-macos/llama -output build-macos/llama-universal
install build-macos/llama-universal "${macos_binary}" \
    "${framework}/macos-arm64_x86_64/dSYMs/macos-llama.framework.dSYM"
