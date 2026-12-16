#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
compiler=${CXX:-g++}
engine=${GODOT_BIN:-godot}
if [[ -z ${GODOT_BIN:-} && -x runtime/godot ]]; then engine="$PWD/runtime/godot"; fi
version=$("$engine" --version)
if [[ "$version" != 4.7.2.* ]]; then
  echo "Expected Godot 4.7.2, found $version" >&2
  exit 1
fi
cp -R client "$tmp/client"
mkdir -p "$tmp/client/.godot" "$tmp/data"
printf '%s\n' res://pool.gdextension > "$tmp/client/.godot/extension_list.cfg"
flags=(-std=c++20 -O2 -Wall -Wextra -Werror -ffp-contract=off)
"$compiler" "${flags[@]}" physics/pool.cpp tests/physics.cpp -o "$tmp/physics_test"
"$tmp/physics_test" | tee "$tmp/native.log"
"$compiler" "${flags[@]}" -shared -fPIC physics/pool.cpp physics/adapter.cpp -o "$tmp/client/bin/libpool.so"
export XDG_DATA_HOME="$tmp/data"
run_scene() {
  local script=$1 marker=$2
  timeout 90 "$engine" --headless --path "$tmp/client" -s "res://$script" 2>&1 | tee "$tmp/log"
  if grep -Eq 'SCRIPT ERROR:|^ERROR:' "$tmp/log" || ! grep -Fq "$marker" "$tmp/log"; then
    echo "Godot check failed for $script" >&2
    return 1
  fi
}
run_scene rules_test.gd 'Rule fixture failures: 0'
RULES_VECTORS="$PWD/tests/rules_vectors.json" run_scene rules_vectors_test.gd 'failures: 0'
PROTO_VECTORS="$PWD/tests/proto_vectors.json" run_scene pb_test.gd 'failures: 0'
run_scene spin_test.gd 'Spin control fixture failures: 0'
run_scene online_test.gd 'Online UI fixture failures: 0'
run_scene online_flow_test.gd 'Online flow fixture failures: 0'
run_scene chat_test.gd 'Chat fixture failures: 0'
run_scene monetize_test.gd 'Monetization fixture failures: 0'
run_scene i18n_test.gd 'I18N fixture failures: 0'
run_scene cpu_test.gd 'CPU level fixture failures: 0'
run_scene profile_test.gd 'Profile fixture failures: 0'
run_scene bracket_test.gd 'Bracket fixture failures: 0'
run_scene hud_test.gd 'HUD fixture failures: 0'
run_scene premium_test.gd 'Premium UI fixture failures: 0'
run_scene i18n_menu_test.gd 'Menu strings fixture failures: 0'
run_scene menu_test.gd 'Menu and progression fixture failures: 0'
run_scene aimguide_test.gd 'Aim guide fixture failures: 0'
run_scene fx_test.gd 'Sound and feedback fixture failures: 0'
run_scene match_test.gd 'Rack completed from break'
# 9-ball runs after the 8-ball match: scenes share one user-data folder, so it must not change what earlier scenes see.
NINE_VECTORS="$PWD/tests/nine_vectors.json" run_scene nine_test.gd '9-ball fixture failures: 0'
run_scene replay_test.gd 'Replay digest '
native=$(grep -o 'digest=[0-9a-f]*' "$tmp/native.log" | head -1 | cut -d= -f2)
godot_digest=$(grep -o 'Replay digest [0-9a-f]*' "$tmp/log" | awk '{print $3}')
if [[ -z $native || $native != "$godot_digest" ]]; then
  echo "Replay digest through the extension ($godot_digest) differs from the native test ($native)" >&2
  exit 1
fi
echo "Extension replay digest matches native: $native"
