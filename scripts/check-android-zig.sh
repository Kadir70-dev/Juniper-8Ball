#!/usr/bin/env bash
# Builds the arm64 engine object exactly as scripts/build-android-zig.sh does, links it into the native regression
# test, runs that under qemu-aarch64 and requires its replay trace to match the host build line for line.
# Needs: Zig (pip install ziglang), qemu-aarch64-static (apt install qemu-user-static), g++.
set -euo pipefail
cd "$(dirname "$0")/.."
zig=(${ZIG:-python3 -m ziglang})
qemu=${QEMU:-qemu-aarch64-static}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"${zig[@]}" c++ -target aarch64-linux-musl -std=c++20 -O2 -ffp-contract=off -fno-fast-math -fPIC -fno-exceptions -fno-rtti \
  -fno-stack-protector -fno-unwind-tables -fno-asynchronous-unwind-tables -Wall -Wextra -Werror -c physics/pool.cpp -o "$work/pool.o"
"${zig[@]}" c++ -target aarch64-linux-musl -std=c++20 -O2 -ffp-contract=off -static "$work/pool.o" tests/physics.cpp -o "$work/arm64_test"
REPLAY_TRACE="$work/arm64.txt" "$qemu" "$work/arm64_test" | tee "$work/arm64.log" | grep -E 'REPLAY|passed'
g++ -std=c++20 -O2 -ffp-contract=off physics/pool.cpp tests/physics.cpp -o "$work/host_test"
REPLAY_TRACE="$work/host.txt" "$work/host_test" > /dev/null
cmp "$work/arm64.txt" "$work/host.txt"
echo "arm64 (Zig, qemu) and host (g++) replay traces identical: $(wc -l < "$work/host.txt") ticks"
