#!/usr/bin/env bash
# Runs the P1-P8 measurement scenarios (tests/measure.cpp) and writes docs/research/measurements/juniper-sim<N>.csv.
# With QEMU=1 also runs the same harness for arm64 (Zig + qemu-aarch64-static) and requires identical output.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
g++ -std=c++20 -O2 -ffp-contract=off -Wall -Wextra -Werror physics/pool.cpp tests/measure.cpp -o "$work/measure"
"$work/measure" > "$work/host.csv"
sim=$(strings "$work/measure" | grep -o 'JUNIPER_SIM_VERSION=[0-9]*' | head -1 | cut -d= -f2)
mkdir -p docs/research/measurements
cp "$work/host.csv" "docs/research/measurements/juniper-sim${sim:-unknown}.csv"
if [[ ${QEMU:-0} == 1 ]]; then
  ${ZIG:-python3 -m ziglang} c++ -target aarch64-linux-musl -std=c++20 -O2 -ffp-contract=off -static physics/pool.cpp tests/measure.cpp -o "$work/measure-a64"
  qemu-aarch64-static "$work/measure-a64" > "$work/a64.csv"
  cmp "$work/host.csv" "$work/a64.csv"
  echo "arm64 output identical"
fi
echo "wrote docs/research/measurements/juniper-sim${sim:-unknown}.csv ($(($(wc -l < "$work/host.csv")-1)) measurements)"
