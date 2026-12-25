#!/bin/zsh
# usage: link-engine.sh outdir -> outdir/llama.framework usable through DYLD_FRAMEWORK_PATH
W=/private/tmp/keyvox-vibes10x/mac; B=$W/engine-build; O=$1; mkdir -p $O
cp -R $W/harness/llama.xcframework/macos-arm64_x86_64/llama.framework $O/ 2>/dev/null
L=(); for a in $(find $B -name "*.a"); do L+=(-Wl,-force_load,$a); done
xcrun clang++ -dynamiclib -arch arm64 -mmacosx-version-min=13.3 -O2 $L -framework Foundation -framework Metal -framework Accelerate -install_name @rpath/llama.framework/Versions/Current/llama -o $O/llama.framework/Versions/A/llama && codesign -f -s - $O/llama.framework/Versions/A/llama
