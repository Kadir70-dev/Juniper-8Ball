#!/usr/bin/env bash
# Runs only on a booted Android test device/emulator and a debuggable APK.
set -euo pipefail
apk=${1:?debug APK required}
out=${2:?output directory required}
pkg=com.kadir70dev.juniper8ball
mkdir -p "$out"
adb wait-for-device
cleanup() {
  adb shell am force-stop "$pkg" >/dev/null 2>&1 || true
  adb shell run-as "$pkg" rm -f files/device_qa.flag files/qa_*.png >/dev/null 2>&1 || true
  adb shell wm size reset >/dev/null 2>&1 || true
}
trap cleanup EXIT
adb shell wm size 720x1560
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell input keyevent 82
adb install -r "$apk"
adb shell monkey -p "$pkg" 1 >/dev/null
sleep 5
adb shell am force-stop "$pkg"
adb shell run-as "$pkg" mkdir -p files
adb shell run-as "$pkg" touch files/device_qa.flag
adb logcat -c
adb shell monkey -p "$pkg" 1 >/dev/null
wait_log() {
  local pattern=$1 secs=${2:-45}
  for j in $(seq 1 "$secs"); do
    if adb logcat -d | grep -F "$pattern" > /dev/null; then return 0; fi
    sleep 1
  done
  adb logcat -d > "$out/logcat.txt"
  echo "Missing device evidence: $pattern" >&2
  return 1
}
wait_log 'DEVICE_QA READY'
sleep 4
adb exec-out screencap -p > "$out/home.png"
# ADB pixels are mapped from the actual screenshot extent into the centred 1040x690 logical canvas.
tap_at() {
  local x=$1 y=$2
  read -r px py < <(python3 - "$out/home.png" "$x" "$y" <<'PY'
import struct,sys
with open(sys.argv[1],"rb") as f:
    b=f.read(24)
w,h=struct.unpack(">II",b[16:24])
assert w>h, f"Expected landscape, got {w}x{h}"
scale=min(w/1040,h/690)
print(round((w-1040*scale)/2+float(sys.argv[2])*scale),round((h-690*scale)/2+float(sys.argv[3])*scale))
PY
)
  adb shell input tap "$px" "$py"
}
# A slow emulator can drop a tap that lands while the app is still loading, so retry it.
tap_until() {
  local x=$1 y=$2 pattern=$3
  for attempt in 1 2 3 4 5; do
    tap_at "$x" "$y"
    if wait_log_quiet "$pattern" 12; then return 0; fi
  done
  wait_log "$pattern" 1
}
wait_log_quiet() {
  local pattern=$1 secs=$2
  for j in $(seq 1 "$secs"); do
    if adb logcat -d | grep -F "$pattern" > /dev/null; then return 0; fi
    sleep 1
  done
  return 1
}
tap_until 208 189 'DEVICE_QA PHASE venues'
sleep 2
tap_until 283 470 'DEVICE_QA PHASE table'
sleep 4
adb exec-out screencap -p > "$out/table.png"
tap_until 850 635 'DEVICE_QA SHOT_ACCEPTED'
adb exec-out screencap -p > "$out/break.png"
sleep 6
adb exec-out run-as "$pkg" cat files/device_qa.json > "$out/frame-times.json"
for tag in home venues table break table9 break9; do
  adb exec-out run-as "$pkg" cat "files/qa_$tag.png" > "$out/app_$tag.png" 2>/dev/null || rm -f "$out/app_$tag.png"
done
adb logcat -d > "$out/logcat.txt"
adb shell dumpsys gfxinfo "$pkg" > "$out/gfxinfo.txt"
adb shell getprop ro.product.model > "$out/device.txt"
adb shell getprop ro.build.version.release >> "$out/device.txt"
adb shell run-as "$pkg" rm -f files/device_qa.flag
python3 - "$out/frame-times.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1]))
assert 'home' in p and 'table' in p, p
for name, metrics in p.items():
    print(name, 'fps=', round(metrics['fps'],2), 'p95_ms=',round(metrics['p95_ms'],2))
PY
# Second pass: 9-ball against the computer from the venues screen (touch only).
adb shell am force-stop "$pkg"
adb shell run-as "$pkg" touch files/device_qa.flag
adb logcat -c
adb shell monkey -p "$pkg" 1 >/dev/null
wait_log 'DEVICE_QA READY'
sleep 4
tap_until 208 189 'DEVICE_QA PHASE venues'
sleep 2
tap_until 633 470 'DEVICE_QA PHASE table GAME 9'
sleep 4
tap_until 850 635 'DEVICE_QA SHOT_ACCEPTED 1 GAME 9'
sleep 5
adb exec-out run-as "$pkg" cat files/device_qa.json > "$out/frame-times-9ball.json"
adb exec-out screencap -p > "$out/screen_9ball.png"
adb logcat -d > "$out/logcat-9ball.txt"
for tag in table9 break9; do
  adb exec-out run-as "$pkg" cat "files/qa_$tag.png" > "$out/app_$tag.png" 2>/dev/null || rm -f "$out/app_$tag.png"
done
grep -c 'Program linking failed' "$out/logcat.txt" "$out/logcat-9ball.txt" || true
# A failed canvas shader draws nothing, so it must fail the run even if a stale frame has content.
if grep -h 'CanvasShaderGLES3: Program linking failed' "$out/logcat.txt" "$out/logcat-9ball.txt" >/dev/null; then
  grep -h -A1 'Program linking failed' "$out/logcat.txt" | head -4 >&2
  echo "Canvas shader failed to link (uniform limit)" >&2
  exit 1
fi
# A uniform frame compresses to a few KB; a rendered table is far larger.
for f in app_table app_break app_table9; do
  size=$(stat -c %s "$out/$f.png")
  [ "$size" -gt 30000 ] || { echo "$f looks blank ($size bytes)" >&2; exit 1; }
  echo "$f has content ($size bytes)"
done
echo "Android emulator touch / launch / shot smoke test PASSED"
