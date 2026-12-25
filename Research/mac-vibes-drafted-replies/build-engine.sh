#!/bin/zsh
# Builds the patched Apple silicon Mac engine for the test host into $W/engine-exact.
# usage: build-engine.sh
set -euo pipefail
here=${0:A:h}; W=/private/tmp/keyvox-vibes10x/mac
git -c advice.detachedHead=false clone --quiet --depth 1 --branch b9093 https://github.com/ggml-org/llama.cpp.git $W/engine-src
[[ $(git -C $W/engine-src rev-parse HEAD) == 1e5ad35d560b90a8ac447d149c8f8447ae1fcaa0 ]] || { echo "b9093 has moved" >&2; exit 1; }
git -C $W/engine-src apply $here/ggml-metal-single-row-kernels.diff
cmake -G Ninja -B $W/engine-build -S $W/engine-src -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF \
  -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_TOOLS=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_SERVER=OFF -DLLAMA_BUILD_COMMON=OFF \
  -DGGML_METAL_EMBED_LIBRARY=ON -DGGML_BLAS_DEFAULT=ON -DGGML_METAL=ON -DGGML_METAL_USE_BF16=ON -DGGML_NATIVE=OFF \
  -DGGML_OPENMP=OFF -DLLAMA_OPENSSL=OFF -DCMAKE_OSX_DEPLOYMENT_TARGET=13.3 -DCMAKE_OSX_ARCHITECTURES=arm64
ninja -C $W/engine-build -j5
$here/link-engine.sh $W/engine-exact
