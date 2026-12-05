#!/usr/bin/env bash
# Account and leaderboard client against a real server: juniperd with PostgreSQL (JUNIPER_TEST_PG) runs client/account_test.gd.
# Usage: JUNIPER_TEST_PG=postgres://... GODOT_BIN=... bash scripts/account-proof.sh
set -euo pipefail
cd "$(dirname "$0")/.."
: "${JUNIPER_TEST_PG:?set JUNIPER_TEST_PG to a PostgreSQL URL}"
tmp=$(mktemp -d); trap 'kill $srv 2>/dev/null || true; rm -rf "$tmp"' EXIT
(cd server && go build -o "$tmp/juniperd" ./cmd/juniperd)
port=$((22000 + RANDOM % 20000))
JUNIPER_DB_URL="$JUNIPER_TEST_PG" JUNIPER_SIGNING_KEY="account-proof-signing-key-$(date +%s%N)" "$tmp/juniperd" -addr "" -ws "127.0.0.1:$port" > "$tmp/server.log" 2>&1 &
srv=$!
for _ in $(seq 50); do (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null && break; sleep 0.1; done
(exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null || { echo "juniperd did not start:"; cat "$tmp/server.log"; exit 1; }
cp -R client "$tmp/client"; mkdir -p "$tmp/client/.godot" "$tmp/data"
printf '%s\n' res://pool.gdextension > "$tmp/client/.godot/extension_list.cfg"
g++ -std=c++20 -O2 -ffp-contract=off -shared -fPIC physics/pool.cpp physics/adapter.cpp -o "$tmp/client/bin/libpool.so"
XDG_DATA_HOME="$tmp/data" JUNIPER_WS="ws://127.0.0.1:$port/ws" timeout 120 "${GODOT_BIN:-godot}" --headless --path "$tmp/client" -s res://account_test.gd 2>&1 | tee "$tmp/log" | grep -E "^(PASS|FAIL)|failures"
grep -q "Account fixture failures: 0" "$tmp/log"
