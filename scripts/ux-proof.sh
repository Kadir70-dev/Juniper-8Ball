#!/usr/bin/env bash
# Renders the feedback moments (strike, pot streak, foul, turn banner, confetti) under Xvfb and saves PNGs.
# Usage: bash scripts/ux-proof.sh [output-dir]   (needs Godot 4.7.2, g++ and Xvfb)
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(realpath -m "${1:-/tmp/juniper-ux-proof}")
tmp=$(mktemp -d)
engine=${GODOT_BIN:-godot}
if [[ -z ${GODOT_BIN:-} && -x runtime/godot ]]; then engine="$PWD/runtime/godot"; fi
display=$((100 + RANDOM % 50))
Xvfb ":$display" -screen 0 1040x690x24 -nolisten tcp > "$tmp/xvfb.log" 2>&1 &
xvfb=$!
trap 'kill $xvfb 2>/dev/null || true; rm -rf "$tmp"' EXIT
cp -R client "$tmp/client"
mkdir -p "$tmp/client/.godot" "$tmp/client/bin" "$tmp/data" "$out"
printf '%s\n' res://pool.gdextension > "$tmp/client/.godot/extension_list.cfg"
g++ -std=c++20 -O2 -ffp-contract=off -shared -fPIC physics/pool.cpp physics/adapter.cpp -o "$tmp/client/bin/libpool.so"
sleep 1
DISPLAY=":$display" XDG_DATA_HOME="$tmp/data" JUNIPER_SHOTS="$out" timeout 180 "$engine" --path "$tmp/client" --resolution 1040x690 -s res://fx_proof.gd 2>&1 | grep -v "^$" | tail -5
ls "$out"

DISPLAY=":$display" XDG_DATA_HOME="$tmp/data" JUNIPER_SHOTS="$out" timeout 180 "$engine" --path "$tmp/client" --resolution 1040x690 -s res://menu_proof.gd 2>&1 | grep -v "^$" | tail -5
ls "$out"
