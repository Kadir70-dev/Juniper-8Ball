#!/usr/bin/env bash
# NDK-free build of the Android arm64-v8a physics library, for machines that cannot reach Google's NDK downloads.
# Uses Zig's clang (pip install ziglang, or ZIG=/path/to/zig) for code generation and LLVM's ld.lld to link against
# link-time stand-ins for bionic's libc.so and libm.so (scripts/android-zig/stub_*.c): the library records only the
# names libc.so and libm.so, and Android's loader binds them to the real bionic libraries.
# The NDK route (scripts/build-android.sh) stays the CI default. Same -ffp-contract=off as every other build, so replays
# stay bit-identical; scripts/check-android-zig.sh proves that by running the same object under qemu-aarch64.
set -euo pipefail
cd "$(dirname "$0")/.."
zig=(${ZIG:-python3 -m ziglang})
lld=${LLD:-ld.lld}
target=aarch64-linux-musl   # headers and code generation only; nothing from musl is linked
out=${1:-client/bin/android/arm64-v8a}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$out" "$work/stub"
"${zig[@]}" cc -target $target -shared -nostdlib -fPIC -Wl,-soname,libc.so scripts/android-zig/stub_libc.c -o "$work/stub/libc.so"
"${zig[@]}" cc -target $target -shared -nostdlib -fPIC -Wl,-soname,libm.so scripts/android-zig/stub_libm.c -o "$work/stub/libm.so"
flags=(-target $target -std=c++20 -O2 -ffp-contract=off -fno-fast-math -fPIC -fno-exceptions -fno-rtti -fno-stack-protector
  -fno-unwind-tables -fno-asynchronous-unwind-tables -Wall -Wextra -Werror -c)
"${zig[@]}" c++ "${flags[@]}" physics/pool.cpp -o "$work/pool.o"
"${zig[@]}" c++ "${flags[@]}" physics/adapter.cpp -o "$work/adapter.o"
"${zig[@]}" c++ "${flags[@]}" scripts/android-zig/shim.cpp -o "$work/shim.o"
"$lld" -m aarch64linux -shared -soname libpool.so --hash-style=both -z max-page-size=16384 -z noexecstack -z relro -z now \
  --build-id --strip-all --no-undefined -o "$out/libpool.so" "$work/pool.o" "$work/adapter.o" "$work/shim.o" "$work/stub/libc.so" "$work/stub/libm.so"
# Only bionic libraries may be needed, and only plain C symbols imported.
needed=$(readelf -d "$out/libpool.so" | sed -n 's/.*Shared library: \[\(.*\)\]/\1/p' | sort | tr '\n' ' ')
test "$needed" = "libc.so libm.so " || { echo "unexpected NEEDED: $needed" >&2; exit 1; }
readelf -d "$out/libpool.so" | grep -q TEXTREL && { echo "text relocations" >&2; exit 1; }
strings "$out/libpool.so" | grep -q 'JUNIPER_SIM_VERSION=' || { echo "simulation tag missing" >&2; exit 1; }
echo "built $out/libpool.so (needs: $needed; imports: $(readelf --dyn-syms -W "$out/libpool.so" | awk '$7=="UND" && $8!="" {print $8}' | sort | tr '\n' ' '))"
