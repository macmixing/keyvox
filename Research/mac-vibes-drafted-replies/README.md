# Whole-Reply Drafting On The Mac Graphics Chip

A prototype that guesses the whole rewrite from the dictated text, checks up to 64 tokens in one pass, and makes close choices again with exactly the numbers one token at a time gives.

- `Packages/KeyVoxLocalInference/Sources` holds the package code.
- `ggml-metal-single-row-kernels.diff` is the engine patch for llama.cpp `b9093`. It adds `ggml_metal_set_single_row_kernels(bool)`, off by default.
- `harness` is the test host, `vibebench`. `LIDev` is the package on `develop`, `LIPR` the three-token drafting this branch starts from, `LINew` the prototype (the same files as in the package), and `LIExp` the prototype with counters and adjustable limits. `AppDev`, `AppPR`, and `AppNew` are the Mac app's rewrite files on top of each.

The package code needs the patched engine: it looks the switch up without a fallback, and the vendored `llama.xcframework` on this branch does not have it.

`DraftedReplyWriterTests` still describes the three-token writer and does not match the prototype's protocol.

## Build

The test host reads fixed paths under `/private/tmp/keyvox-vibes10x/mac`. From the repository root:

```sh
R=$PWD/Research/mac-vibes-drafted-replies; W=/private/tmp/keyvox-vibes10x/mac
mkdir -p $W/src-develop && cp -R $R/harness $W/
git archive 9039e5bf Packages | tar -x -C $W/src-develop --exclude='*/ios-arm64*' --exclude='*.dSYM*'
cp -R $W/src-develop/Packages/KeyVoxLocalInference/Artifacts/llama.xcframework/macos-arm64_x86_64 $W/harness/llama.xcframework/
$R/build-engine.sh
cd $W/harness && swift build -c release -j 5 --scratch-path $W/build
```

## Run

Start the binary directly. `nice` and `env` drop `DYLD_FRAMEWORK_PATH`, and the host lowers its own priority. The model is read from the KeyVox models folder.

```sh
B=$W/build/release/vibebench; export DYLD_FRAMEWORK_PATH=$W/engine-exact
$B compare polished proof 60 3 dev,new
env -u DYLD_FRAMEWORK_PATH $B ref polished proof 0 100
$B check polished proof new 0.3 0 100
```

`ref` writes the answers of the `develop` code on the vendored engine, and `check` compares a writer with them. The writers are `dev`, `pr`, `new`, and `exp`. `exp` takes the lead limit from the command and reports the leads a wide pass got wrong.

## Texts

`$W/texts.json` is not included. It maps a set name to a list of strings. The host reads `w44` for its sample, and `identity`, `proof`, and `cand100` in its stress checks. Other sets are named on the command line.
