#!/usr/bin/env bash
# Verifies the packaged LAN test bundle the way it will be used, without the repository: unpacks it into a clean directory,
# runs its launcher (server + desktop client), joins from a second copy of the packaged client through the laptop's LAN address
# (typed in the short form a person would type on the phone), and simulates a Wi-Fi drop by freezing that second client until
# the server notices, then letting it go. Usage: bash scripts/lan-bundle-verify.sh BUNDLE.tar.gz [output-dir]
set -euo pipefail
bundle=$(realpath "$1")
out=$(realpath -m "${2:-/tmp/lan-bundle-verify}")
rm -rf "$out"; mkdir -p "$out/shots"
tar -C "$out" -xzf "$bundle"
b=$(echo "$out"/juniper-lan-test-*)
display=$((80 + RANDOM % 9))
Xvfb ":$display" -screen 0 2120x720x24 -nolisten tcp > "$out/xvfb.log" 2>&1 &
pids=($!)
cleanup() { for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done; }
trap cleanup EXIT
sleep 1
export DISPLAY=":$display"
ffmpeg -loglevel error -y -f x11grab -framerate 8 -video_size 2120x700 -i ":$display" -c:v libx264 -preset ultrafast -pix_fmt yuv420p "$out/both-windows.mp4" > "$out/ffmpeg.log" 2>&1 &
rec=$!
port=$((22000 + RANDOM % 20000))
# The launcher exactly as a person runs it; the hooks only add the autoplay driver, a window position and short liveness timeouts.
JUNIPER_PORT=$port JUNIPER_PING=1s JUNIPER_IDLE=4s JUNIPER_ENGINE_ARGS="--position 0,0 --resolution 1040x690" \
  JUNIPER_CLIENT_ARGS="--drive=host --shots=$out/shots" "$b/start-lan-test.sh" > "$out/launcher.out" 2>&1 &
launcher=$!
pids+=("$launcher")
for _ in $(seq 150); do grep -q "ONLINE joined room" "$b/logs/client.log" 2>/dev/null && break; sleep 0.2; done
room=$(sed -n 's/.*ONLINE joined room \([A-Z0-9]*\) as seat.*/\1/p' "$b/logs/client.log" | head -1)
[ -n "$room" ] || { echo "the desktop client never created a room"; cat "$out/launcher.out"; tail -20 "$b/logs/client.log"; exit 1; }
lan_ip=$(sed -n 's/^ *type this in the .Server. box: *\([0-9.]*\).*/\1/p' "$out/launcher.out" | head -1)
[ -n "$lan_ip" ] || { echo "the launcher did not print a phone address"; cat "$out/launcher.out"; exit 1; }
echo "room $room; the launcher told the phone to use $lan_ip"
mkdir -p "$out/phone-data"
# The stand-in for the phone: the packaged client from the same bundle, reaching the server over the LAN address, short form.
(cd "$b/client" && XDG_DATA_HOME="$out/phone-data" exec ./godot --position 1070,0 --resolution 1040x690 --main-pack game.pck -- \
  --server="$lan_ip:$port" --drive=guest --room="$room" --shots="$out/shots/phone" > "$out/phone.log" 2>&1) &
phone=$!
pids+=("$phone")
trace="$b/logs/server-trace.jsonl"
for _ in $(seq 300); do
  [ "$(grep -c '"ev":"shot_accepted"' "$trace" 2>/dev/null || true)" -ge 3 ] && break
  sleep 0.2
done
# Wi-Fi drop: the phone process stops answering (no reads, no pongs, nothing sent), as when Wi-Fi goes away or the app sleeps.
kill -STOP "$phone"
echo "phone stand-in frozen (simulated Wi-Fi drop)"
for _ in $(seq 150); do grep -q '"ev":"disconnect".*"seat":1' "$trace" 2>/dev/null && break; sleep 0.2; done
grep -q '"ev":"disconnect".*"seat":1' "$trace" || { echo "the server never noticed the silent phone"; exit 1; }
echo "server noticed the silent phone"
sleep 1
kill -CONT "$phone"
echo "phone stand-in released (Wi-Fi back)"
deadline=$((SECONDS + ${VERIFY_TIMEOUT:-240}))
for p in "$phone" "$launcher"; do
  while kill -0 "$p" 2>/dev/null; do
    [ $SECONDS -gt $deadline ] && { echo "timed out waiting for the rack to finish"; tail -5 "$out/phone.log" "$b/logs/client.log"; exit 1; }
    sleep 0.5
  done
done
sleep 1
kill "$rec" 2>/dev/null || true
wait "$rec" 2>/dev/null || true
"$b/start-lan-test.sh" status > "$out/status.txt" 2>&1 || true
python3 - "$out" "$b" <<'PY'
import json, re, sys
out, b = sys.argv[1], sys.argv[2]
trace = [json.loads(l) for l in open(f"{b}/logs/server-trace.jsonl")]
acc = [e for e in trace if e["ev"] == "shot_accepted"]
seqs = [e["seq"] for e in acc]
ok = True
def check(cond, msg):
    global ok
    print(("PASS " if cond else "FAIL ") + msg)
    ok = ok and cond
launcher = open(f"{out}/launcher.out").read()
check(re.search(r"type this in the 'Server' box: +(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)", launcher) is not None, "launcher printed a private LAN address for the phone")
check("Self-check: the server answers on" in launcher, "launcher self-check reached the server on the LAN address")
check(seqs == list(range(len(seqs))), f"server accepted shots 0..{len(seqs)-1} once each, in order")
final = acc[-1]
check(final["winner"] >= 0, f"rack finished: winner seat {final['winner']}, digest {final['digest']}")
host = open(f"{b}/logs/client.log", errors="replace").read()
phone = open(f"{out}/phone.log", errors="replace").read()
for name, text in (("desktop", host), ("phone stand-in", phone)):
    f = re.findall(r"ONLINE FINAL winner=(\d+) seat=(\d) digest=([0-9a-f]{16}) shots=(\d+)", text)
    f = f[-1] if f else None
    check(f is not None and int(f[0]) == final["winner"] and f[2] == final["digest"] and int(f[3]) == len(seqs),
          f"{name}: observed winner {f and f[0]}, digest {f and f[2]}, shots {f and f[3]}")
    check("DESYNC" not in text and "MISMATCH" not in text, f"{name}: no desync or digest mismatch")
dis = [i for i, e in enumerate(trace) if e["ev"] == "disconnect" and e["seat"] == 1]
rej = [i for i, e in enumerate(trace) if e["ev"] == "rejoin" and e["seat"] == 1]
check(bool(dis) and bool(rej) and rej[0] > dis[0], "server saw the phone go silent, then rejoin with its saved seat")
check(re.search(r"restored \d+ shots; seat 1, turn \d; local digest ([0-9a-f]{16}), server digest \1: OK", phone) is not None, "phone stand-in rebuilt the table from history and the digest matched")
check(re.search(r"connecting to ws://[0-9.]+:\d+/ws as Player", phone) is not None, "phone stand-in was given a bare address and used the normalised ws://HOST:PORT/ws")
check(not [e for e in trace if e["ev"] == "shot_rejected"], "no shot was rejected")
st = open(f"{out}/status.txt").read()
check("last accepted shot" in st and f'"seq":{final["seq"]}' in st and final["digest"] in st, "status command reports the last accepted shot and digest")
print("RESULT", "PASS" if ok else "FAIL")
sys.exit(0 if ok else 1)
PY
