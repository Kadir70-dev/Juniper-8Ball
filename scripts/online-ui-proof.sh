#!/usr/bin/env bash
# Plays one rack of online 8-ball through the Godot UI: the Go server and two Godot windows on localhost (one X display), the
# host creating a room and the guest joining by code. The guest is killed right after the server accepts one of its shots,
# then relaunched, and must take its seat back with that shot applied exactly once. Output: screenshots, a screen recording,
# the server trace, each client's log and a verdict. Usage: bash scripts/online-ui-proof.sh [output-dir] [freeze-after-shot]
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
out=$(realpath -m "${1:-/tmp/online-ui-proof}")
freeze=${2:-2}
rm -rf "$out"; mkdir -p "$out/shots"
engine=${GODOT_BIN:-godot}
if [[ -z ${GODOT_BIN:-} && -x runtime/godot ]]; then engine="$root/runtime/godot"; fi
export CGO_CXXFLAGS="-O2 -ffp-contract=off"
# Godot project copy with the native library, as scripts/check-offline.sh does.
cp -R client "$out/client"
mkdir -p "$out/client/.godot" "$out/client/bin"
printf '%s\n' res://pool.gdextension > "$out/client/.godot/extension_list.cfg"
g++ -std=c++20 -O2 -ffp-contract=off -shared -fPIC physics/pool.cpp physics/adapter.cpp -o "$out/client/bin/libpool.so"
(cd server && go build -o "$out/juniperd" ./cmd/juniperd)
port=$((21000 + RANDOM % 20000))
ws="ws://127.0.0.1:$port/ws"
display=$((90 + RANDOM % 9))
Xvfb ":$display" -screen 0 2120x720x24 -nolisten tcp > "$out/xvfb.log" 2>&1 &
xvfb=$!
pids=("$xvfb")
cleanup() { for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done; }
trap cleanup EXIT
sleep 1
export DISPLAY=":$display"
"$out/juniperd" -addr "" -ws "127.0.0.1:$port" -trace "$out/server-trace.jsonl" > "$out/server.log" 2>&1 &
pids+=($!)
for _ in $(seq 50); do (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null && break; sleep 0.1; done
ffmpeg -loglevel error -y -f x11grab -framerate 8 -video_size 2120x700 -i ":$display" -c:v libx264 -preset ultrafast -pix_fmt yuv420p "$out/both-windows.mp4" > "$out/ffmpeg.log" 2>&1 &
rec=$!
launch() {  # name, x position, data directory name (the saved seat lives there), extra arguments...
  local name=$1 x=$2 data=$3; shift 3
  mkdir -p "$out/data-$data"
  XDG_DATA_HOME="$out/data-$data" "$engine" --path "$out/client" --position "$x,0" --resolution 1040x690 -- --server="$ws" "$@" > "$out/$name.log" 2>&1 &
  echo $!
}
host=$(launch host 0 host --drive=host --shots="$out/shots")
for _ in $(seq 100); do grep -q "ONLINE joined room" "$out/host.log" 2>/dev/null && break; sleep 0.2; done
room=$(sed -n 's/.*ONLINE joined room \([A-Z0-9]*\) as seat.*/\1/p' "$out/host.log" | head -1)
[ -n "$room" ] || { echo "host never created a room"; tail -20 "$out/host.log"; exit 1; }
echo "room code $room"
guest=$(launch guest1 1070 guest --drive=guest --room="$room" --shots="$out/shots/guest1" --freeze-after="$freeze")
# Wait until the server has accepted the guest's shot number $freeze, then kill the guest hard (SIGKILL): it never read the reply.
for _ in $(seq 600); do
  n=$(grep -c '"ev":"shot_accepted".*"seat":1' "$out/server-trace.jsonl" 2>/dev/null || true)
  [ "${n:-0}" -ge "$freeze" ] && break
  sleep 0.2
done
[ "${n:-0}" -ge "$freeze" ] || { echo "the guest never had $freeze shots accepted"; exit 1; }
grep -q "DRIVER frozen after shot $freeze" "$out/guest1.log" || { echo "guest was not frozen before the kill"; exit 1; }
kill -9 "$guest"
echo "guest killed after the server accepted its shot $freeze (seq $(grep '"ev":"shot_accepted".*"seat":1' "$out/server-trace.jsonl" | sed -n "${freeze}p" | sed 's/.*"seq":\([0-9]*\).*/\1/'))"
sleep 3
guest2=$(launch guest2 1070 guest --drive=guest --room="$room" --shots="$out/shots/guest2")
deadline=$((SECONDS + ${PROOF_TIMEOUT:-240}))
for p in "$host" "$guest2"; do
  while kill -0 "$p" 2>/dev/null; do
    if [ $SECONDS -gt $deadline ]; then echo "timed out waiting for the rack to finish"; tail -5 "$out/host.log" "$out/guest2.log"; exit 1; fi
    if grep -q "ONLINE server error room_full" "$out/guest2.log" 2>/dev/null; then echo "relaunched guest did not take its seat back"; exit 1; fi
    sleep 0.5
  done
done
sleep 1
kill "$rec" 2>/dev/null || true
wait "$rec" 2>/dev/null || true
echo "---- verdict"
python3 - "$out" <<'PY'
import json, re, sys
out = sys.argv[1]
trace = [json.loads(l) for l in open(f"{out}/server-trace.jsonl")]
acc = [e for e in trace if e["ev"] == "shot_accepted"]
rej = [e for e in trace if e["ev"] == "shot_rejected"]
seqs = [e["seq"] for e in acc]
ok = True
def check(cond, msg):
    global ok
    print(("PASS " if cond else "FAIL ") + msg)
    ok = ok and cond
check(seqs == list(range(len(seqs))), f"server accepted shots 0..{len(seqs)-1} once each, in order")
final = acc[-1]
check(final["winner"] >= 0, f"server: rack finished, winner seat {final['winner']}, digest {final['digest']}")
def last(pattern, log):
    m = re.findall(pattern, open(f"{out}/{log}.log", errors="replace").read())
    return m[-1] if m else None
for name in ("host", "guest2"):
    f = last(r"ONLINE FINAL winner=(\d+) seat=(\d) digest=([0-9a-f]{16}) shots=(\d+)", name)
    check(f is not None and int(f[0]) == final["winner"] and f[2] == final["digest"] and int(f[3]) == len(seqs),
          f"{name}: observed winner {f and f[0]}, digest {f and f[2]}, shots {f and f[3]} (server: {final['winner']}, {final['digest']}, {len(seqs)})")
for name in ("host", "guest1", "guest2"):
    text = open(f"{out}/{name}.log", errors="replace").read()
    check("DESYNC" not in text and "MISMATCH" not in text, f"{name}: no desync or digest mismatch")
g1 = open(f"{out}/guest1.log", errors="replace").read()
g2 = open(f"{out}/guest2.log", errors="replace").read()
m = re.search(r"sending shot seq=(\d+)", "\n".join(re.findall(r"ONLINE sending shot seq=\d+", g1)[-1:]))
pend = int(m.group(1)) if m else None
check(pend is not None and seqs.count(pend) == 1, f"the interrupted shot (seq {pend}) was accepted by the server exactly once")
check(f"pending shot seq={pend} is already applied, not resent" in g2, "relaunched guest found its pending shot already applied and did not resend it")
check(not [e for e in rej if e.get("seq") == pend], "no duplicate of the interrupted shot reached the server")
rejoin = [e for e in trace if e["ev"] == "rejoin"]
check(len(rejoin) == 1 and rejoin[0]["seat"] == 1, "the guest took seat 1 back with its saved token")
print("rejected shots in trace:", [(e["seq"], e["code"]) for e in rej] or "none")
print("RESULT", "PASS" if ok else "FAIL")
sys.exit(0 if ok else 1)
PY
