#!/usr/bin/env bash
# Builds the Linux x86-64 LAN test bundle from the committed tree: Go server, Godot 4.7.2 runtime, the game pack (the same
# export filters as the Android build), the native physics library and the launcher. Usage: bash scripts/package-lan-bundle.sh [outdir]
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
out=$(realpath -m "${1:-$HOME/juniper-lan-test-dist}")
if [ -n "$(git status --porcelain --untracked-files=no)" ] && [ -z "${ALLOW_DIRTY:-}" ]; then
  echo "Uncommitted changes: commit first so the bundle matches a commit (or set ALLOW_DIRTY=1)." >&2
  exit 1
fi
commit=$(git rev-parse HEAD)
short=${commit:0:7}
engine=${GODOT_BIN:-$root/runtime/godot}
[[ $("$engine" --version) == 4.7.2.* ]] || { echo "Expected Godot 4.7.2" >&2; exit 1; }
name=juniper-lan-test-$short
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
b=$work/$name
mkdir -p "$b/bin" "$b/client/bin" "$b/logs"
export CGO_CXXFLAGS="-O2 -ffp-contract=off"
(cd server && go build -trimpath -ldflags '-s -w -extldflags "-static-libstdc++ -static-libgcc"' -o "$b/bin/juniperd" ./cmd/juniperd)
g++ -std=c++20 -O2 -ffp-contract=off -shared -fPIC -static-libstdc++ -static-libgcc physics/pool.cpp physics/adapter.cpp -o "$b/client/bin/libpool.so"
cp "$engine" "$b/client/godot"
# The game pack: a clean copy of the project with the build info, exported with the Linux desktop preset.
mkdir -p "$work/project" "$work/data"
cp -R client/. "$work/project/"
rm -rf "$work/project/.godot"
printf 'commit=%s branch=%s bundle=lan-test\n' "$commit" "$(git rev-parse --abbrev-ref HEAD)" > "$work/project/build_info.txt"
(cd "$work/project" && XDG_DATA_HOME="$work/data" timeout 180 "$engine" --headless --path . --export-pack "Linux desktop" "$b/client/game.pck" > "$work/export.log" 2>&1) || { cat "$work/export.log"; exit 1; }
cp scripts/lan/start-lan-test.sh scripts/lan/README-LAN-TEST.txt "$b/"
chmod +x "$b/start-lan-test.sh" "$b/bin/juniperd" "$b/client/godot"
sim=$(strings -a "$b/client/bin/libpool.so" | grep -m1 '^JUNIPER_SIM_VERSION=' || true)
cat > "$b/VERSION.txt" <<V
commit:   $commit
branch:   $(git rev-parse --abbrev-ref HEAD)
engine:   $sim   replay digest 9385aa2e0f1c1817 (v10 baseline)
protocol: juniper.v1 over binary WebSocket (ws://HOST:7778/ws)
godot:    $("$engine" --version)
built:    $(date -u +%Y-%m-%dT%H:%M:%SZ) on $(uname -srm)
V
mkdir -p "$out"
tar -C "$work" -czf "$out/$name.tar.gz" "$name"
( cd "$out" && sha256sum "$name.tar.gz" > "$name.tar.gz.sha256" && cat "$name.tar.gz.sha256" )
ls -la "$out/$name.tar.gz"
