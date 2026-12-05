#!/usr/bin/env bash
# Two real Godot windows press Quick match against a local server, are paired by GET /queue, and play one rack.
# Usage: bash scripts/quickmatch-proof.sh [output-dir]
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
out=$(realpath -m "${1:-/tmp/quickmatch-proof}")
rm -rf "$out"; mkdir -p "$out/shots"
engine=${GODOT_BIN:-godot}
if [[ -z ${GODOT_BIN:-} && -x runtime/godot ]]; then engine="$root/runtime/godot"; fi
export CGO_CXXFLAGS="-O2 -ffp-contract=off"
cp -R client "$out/client"
mkdir -p "$out/client/.godot" "$out/client/bin"
printf '%s\n' res://pool.gdextension > "$out/client/.godot/extension_list.cfg"
g++ -std=c++20 -O2 -ffp-contract=off -shared -fPIC physics/pool.cpp physics/adapter.cpp -o "$out/client/bin/libpool.so"
(cd server && go build -o "$out/juniperd" ./cmd/juniperd)
port=$((21000 + RANDOM % 20000))
ws="ws://127.0.0.1:$port/ws"
display=$((90 + RANDOM % 9))
Xvfb ":$display" -screen 0 2120x720x24 -nolisten tcp > "$out/xvfb.log" 2>&1 &
pids=($!)
cleanup() { for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done; }
trap cleanup EXIT
sleep 1
export DISPLAY=":$display"
"$out/juniperd" -addr "" -ws "127.0.0.1:$port" -trace "$out/server-trace.jsonl" > "$out/server.log" 2>&1 &
pids+=($!)
for _ in $(seq 50); do (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null && break; sleep 0.1; done
launch() {
  mkdir -p "$out/data-$1"
  XDG_DATA_HOME="$out/data-$1" "$engine" --path "$out/client" --position "$2,0" --resolution 1040x690 -- --server="$ws" --drive="$1" --shots="$out/shots" --game="${PROOF_GAME:-8}" --chat="${PROOF_CHAT:-0}" > "$out/$1.log" 2>&1 &
  echo $!
}
a=$(launch quick1 0); sleep 3; b=$(launch quick2 1070)
deadline=$((SECONDS + ${PROOF_TIMEOUT:-240}))
for p in "$a" "$b"; do
  while kill -0 "$p" 2>/dev/null; do
    [ $SECONDS -gt $deadline ] && { echo "timed out"; tail -5 "$out/quick1.log" "$out/quick2.log"; exit 1; }
    sleep 0.5
  done
done
python3 - "$out" <<'PY'
import json, re, sys
out = sys.argv[1]
trace = [json.loads(l) for l in open(f"{out}/server-trace.jsonl")]
acc = [e for e in trace if e["ev"] == "shot_accepted"]
rej = [e for e in trace if e["ev"] == "shot_rejected"]
ok = True
def check(c, m):
    global ok
    print(("PASS " if c else "FAIL ") + m); ok = ok and c
rooms = {re.findall(r"joined room ([A-Z0-9]+)", open(f"{out}/{n}.log", errors="replace").read())[-1:][0] if re.findall(r"joined room ([A-Z0-9]+)", open(f"{out}/{n}.log", errors="replace").read()) else None for n in ("quick1", "quick2")}
check(len(rooms) == 1 and None not in rooms, f"both strangers were paired into one room {rooms}")
check([e["seq"] for e in acc] == list(range(len(acc))) and acc, f"server accepted {len(acc)} shots once each, in order")
check(acc and acc[-1]["winner"] >= 0, "rack finished")
for n in ("quick1", "quick2"):
    t = open(f"{out}/{n}.log", errors="replace").read()
    f = re.findall(r"ONLINE FINAL winner=(\d+) seat=(\d) digest=([0-9a-f]{16}) shots=(\d+)", t)
    check(bool(f) and acc and f[-1][2] == acc[-1]["digest"], f"{n}: final digest matches server")
    check("DESYNC" not in t and "MISMATCH" not in t, f"{n}: no desync")
print("rejected shots:", [(e["seq"], e["code"]) for e in rej] or "none")
print("RESULT", "PASS" if ok else "FAIL")
sys.exit(0 if ok else 1)
PY
