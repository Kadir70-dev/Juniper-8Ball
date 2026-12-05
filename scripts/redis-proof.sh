#!/usr/bin/env bash
# Two juniperd processes share one Redis: a player asking quick match on server A and one on server B get the same room.
# Usage: JUNIPER_REDIS_ADDR=127.0.0.1:6379 bash scripts/redis-proof.sh
set -euo pipefail
cd "$(dirname "$0")/.."
: "${JUNIPER_REDIS_ADDR:?}"
tmp=$(mktemp -d); trap 'kill $a $b 2>/dev/null || true; rm -rf "$tmp"' EXIT
(cd server && go build -o "$tmp/juniperd" ./cmd/juniperd)
pa=$((23000 + RANDOM % 9000)); pb=$((pa + 11))
"$tmp/juniperd" -addr "" -ws "127.0.0.1:$pa" > "$tmp/a.log" 2>&1 & a=$!
"$tmp/juniperd" -addr "" -ws "127.0.0.1:$pb" > "$tmp/b.log" 2>&1 & b=$!
sleep 1
grep -q "shared state in Redis" "$tmp/a.log" && grep -q "shared state in Redis" "$tmp/b.log"
for g in "" "&game=9"; do
  curl -s --noproxy '*' "http://127.0.0.1:$pa/queue?wait=5$g" > "$tmp/ra" & c=$!
  sleep 0.3
  curl -s --noproxy '*' "http://127.0.0.1:$pb/queue?wait=5$g" > "$tmp/rb"
  wait $c
  ra=$(cat "$tmp/ra"); rb=$(cat "$tmp/rb")
  echo "server A: $ra  server B: $rb"
  [[ "$ra" == "$rb" && "$ra" != *'""'* ]] || { echo "FAIL not paired across processes"; exit 1; }
done
lone=$(curl -s --noproxy '*' "http://127.0.0.1:$pa/queue?wait=1")
[[ "$lone" == *'"room":""'* ]] || { echo "FAIL lone player paired: $lone"; exit 1; }
echo "PASS quick match paired across two server processes through Redis (8-ball and 9-ball queues), lone player not paired"
