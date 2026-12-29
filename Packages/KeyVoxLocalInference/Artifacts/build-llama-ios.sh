#!/bin/bash
#
# Rebuilds the iPhone and iPad binary of the vendored llama.xcframework from the pinned llama.cpp
# release source with the patches in llama-patches. Every other part of the framework is left as it is.
#
# Usage: build-llama-ios.sh <work-directory>

set -euo pipefail

LLAMA_TAG=b9093
LLAMA_COMMIT=1e5ad35d560b90a8ac447d149c8f8447ae1fcaa0
IOS_MIN_OS_VERSION=16.4

script_dir="$(cd "$(dirname "$0")" && pwd)"
slice_dir="${script_dir}/llama.xcframework/ios-arm64"
mkdir -p "${1:?usage: $0 <work-directory>}"
work_dir="$(cd "$1" && pwd -P)"
source_dir="${work_dir}/llama.cpp"

rm -rf "${source_dir}"
git -c advice.detachedHead=false clone --quiet --depth 1 --branch "${LLAMA_TAG}" https://github.com/ggml-org/llama.cpp.git "${source_dir}"
if [[ "$(git -C "${source_dir}" rev-parse HEAD)" != "${LLAMA_COMMIT}" ]]; then
    echo "error: ${LLAMA_TAG} no longer points at ${LLAMA_COMMIT}" >&2
    exit 1
fi
cd "${source_dir}"
git apply "${script_dir}"/llama-patches/*.patch

# Keeps the work directory out of the binary.
COMMON_FLAGS="-Wno-macro-redefined -Wno-shorten-64-to-32 -Wno-unused-command-line-argument -ffile-prefix-map=${source_dir}=."

# Matches the release script's options. Naming the instruction set keeps newer ones out of ggml's own
# code, because the oldest supported iPhones lack them. The patch checks for dotprod at run time.
cmake -B build -G "Unix Makefiles" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_SYSROOT="$(xcrun --sdk iphoneos --show-sdk-path)" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="${IOS_MIN_OS_VERSION}" \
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
cmake --build build --target llama \
    --parallel "${CMAKE_BUILD_PARALLEL_LEVEL:-$(sysctl -n hw.ncpu)}"

libraries=()
for library in src/libllama.a ggml/src/libggml.a ggml/src/libggml-base.a ggml/src/libggml-cpu.a \
    ggml/src/ggml-metal/libggml-metal.a ggml/src/ggml-blas/libggml-blas.a; do
    libraries+=("-Wl,-force_load,build/${library}")
done
xcrun --sdk iphoneos clang++ -dynamiclib -target "arm64-apple-ios${IOS_MIN_OS_VERSION}" \
    "${libraries[@]}" \
    -framework Foundation -framework Metal -framework Accelerate \
    -install_name @rpath/llama.framework/llama \
    -o build/llama
# The release script gives the device binary its minimum OS version as the SDK version too.
xcrun vtool -set-build-version ios "${IOS_MIN_OS_VERSION}" "${IOS_MIN_OS_VERSION}" -replace \
    -output build/llama build/llama

# The symbol file keeps the names of private functions, and the binary goes without them to stay small.
# The relocation notes hold nothing but the build path.
binary="${slice_dir}/llama.framework/llama"
symbols="${slice_dir}/dSYMs/ios-arm64-llama.framework.dSYM"
rm -rf "${symbols}"
cp build/llama "${binary}"
xcrun dsymutil "${binary}" -o "${symbols}"
rm -rf "${symbols}/Contents/Resources/Relocations"
xcrun strip -x "${binary}"

"${script_dir}/check-llama-ios-rounding.sh" "${work_dir}"
