#!/bin/bash
#
# Rebuilds the Apple silicon Mac binary of the vendored llama.xcframework from the pinned llama.cpp
# release source with the patches in llama-patches/mac. The Intel Mac code comes from the official
# release, and every other part of the framework is left as it is.
#
# Usage: build-llama-mac.sh <work-directory>

set -euo pipefail

LLAMA_TAG=b9093
LLAMA_COMMIT=1e5ad35d560b90a8ac447d149c8f8447ae1fcaa0
RELEASE_SHA256=ef41d89b96bf878a5f908b0b859685f642ba502c3398a1da61c39a50b7580833
MACOS_MIN_OS_VERSION=13.3

script_dir="$(cd "$(dirname "$0")" && pwd)"
slice_dir="${script_dir}/llama.xcframework/macos-arm64_x86_64"
mkdir -p "${1:?usage: $0 <work-directory>}"
work_dir="$(cd "$1" && pwd -P)"
source_dir="${work_dir}/llama.cpp"

release_zip="${work_dir}/llama-${LLAMA_TAG}-xcframework.zip"
curl -fsSL -o "${release_zip}" \
    "https://github.com/ggml-org/llama.cpp/releases/download/${LLAMA_TAG}/llama-${LLAMA_TAG}-xcframework.zip"
if ! echo "${RELEASE_SHA256}  ${release_zip}" | shasum -a 256 -c - >/dev/null; then
    echo "error: the ${LLAMA_TAG} release asset has changed" >&2
    exit 1
fi
unzip -qo "${release_zip}" "*/macos-arm64_x86_64/*" -d "${work_dir}/official"
official_binary="${work_dir}/official/build-apple/llama.xcframework/macos-arm64_x86_64/llama.framework/Versions/A/llama"

rm -rf "${source_dir}"
git -c advice.detachedHead=false clone --quiet --depth 1 --branch "${LLAMA_TAG}" https://github.com/ggml-org/llama.cpp.git "${source_dir}"
if [[ "$(git -C "${source_dir}" rev-parse HEAD)" != "${LLAMA_COMMIT}" ]]; then
    echo "error: ${LLAMA_TAG} no longer points at ${LLAMA_COMMIT}" >&2
    exit 1
fi
cd "${source_dir}"
git apply "${script_dir}"/llama-patches/mac/*.patch

# Keeps the work directory out of the binary.
COMMON_FLAGS="-Wno-macro-redefined -Wno-shorten-64-to-32 -Wno-unused-command-line-argument -ffile-prefix-map=${source_dir}=."

# Matches the release script's options. Naming both architectures like it does selects the same CPU
# kernels as the release, which keeps the output of Macs that run the model on the processor.
cmake -B build -G Xcode \
    -DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="${MACOS_MIN_OS_VERSION}" \
    -DCMAKE_XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED=NO \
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
    -S .
cmake --build build --config Release --target llama \
    --parallel "${CMAKE_BUILD_PARALLEL_LEVEL:-$(sysctl -n hw.ncpu)}" -- -quiet

libraries=()
for library in src/Release/libllama.a ggml/src/Release/libggml.a ggml/src/Release/libggml-base.a \
    ggml/src/Release/libggml-cpu.a ggml/src/ggml-metal/Release/libggml-metal.a ggml/src/ggml-blas/Release/libggml-blas.a; do
    libraries+=("-Wl,-force_load,build/${library}")
done
xcrun --sdk macosx clang++ -dynamiclib -target "arm64-apple-macos${MACOS_MIN_OS_VERSION}" \
    "${libraries[@]}" \
    -framework Foundation -framework Metal -framework Accelerate \
    -install_name @rpath/llama.framework/Versions/Current/llama \
    -o build/llama-arm64

# The symbol file keeps the names of private functions, and the Apple silicon code goes without them
# to stay small. The relocation notes hold nothing but the build path.
binary="${slice_dir}/llama.framework/Versions/A/llama"
symbols="${slice_dir}/dSYMs/macos-llama.framework.dSYM"
lipo "${official_binary}" -thin x86_64 -output build/llama-x86_64
lipo -create build/llama-x86_64 build/llama-arm64 -output build/llama
rm -rf "${symbols}"
xcrun dsymutil build/llama -o "${symbols}"
rm -rf "${symbols}/Contents/Resources/Relocations"
xcrun strip -x build/llama-arm64
lipo -create build/llama-x86_64 build/llama-arm64 -output "${binary}"
