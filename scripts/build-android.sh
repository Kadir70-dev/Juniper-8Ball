#!/usr/bin/env bash
# Builds the native physics library for Android (arm64-v8a, x86_64) with the NDK.
# Needs ANDROID_NDK_HOME (NDK r26 or newer). Not verified on a device yet: see docs/milestone.md.
set -euo pipefail
cd "$(dirname "$0")/.."
ndk=${ANDROID_NDK_HOME:-}
if [[ -z $ndk || ! -d $ndk/toolchains/llvm/prebuilt ]]; then
  echo "ANDROID_NDK_HOME is not set to an installed NDK; cannot build the Android libraries" >&2
  exit 2
fi
host=$(ls "$ndk/toolchains/llvm/prebuilt")
api=${ANDROID_API:-24}
# -ffp-contract=off keeps replays bit-identical with the desktop builds; no libm calls are used by the engine.
flags=(-std=c++20 -O2 -ffp-contract=off -fno-fast-math -Wall -Wextra -Werror -shared -fPIC -static-libstdc++ -Wl,-z,max-page-size=16384 -Wl,--strip-all)
for target in aarch64:arm64-v8a x86_64:x86_64; do
  triple=${target%%:*}; abi=${target##*:}
  out=client/bin/android/$abi
  mkdir -p "$out"
  "$ndk/toolchains/llvm/prebuilt/$host/bin/${triple}-linux-android${api}-clang++" "${flags[@]}" physics/pool.cpp physics/adapter.cpp -o "$out/libpool.so"
  echo "built $out/libpool.so"
done
