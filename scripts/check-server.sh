#!/usr/bin/env bash
# Gate 3 slice 1: build and test the Go authoritative server (it links the shared C++ engine through cgo), then play one
# rack with a server and two separate client processes. Usage: bash scripts/check-server.sh [output-dir]
set -euo pipefail
cd "$(dirname "$0")/../server"
out=${1:-$(mktemp -d)}
mkdir -p "$out"
export CGO_CXXFLAGS="-O2 -ffp-contract=off"   # replays must be bit-identical across architectures
test -z "$(gofmt -l .)" || { echo "gofmt needed:" >&2; gofmt -l . >&2; exit 1; }
go vet ./...
go test -count=1 -race ./...
go build -trimpath -o "$out/juniperd" ./cmd/juniperd
go build -trimpath -o "$out/jclient" ./cmd/jclient
port=$((20000 + RANDOM % 20000))
wsport=$((port + 1))
"$out/juniperd" -addr "127.0.0.1:$port" -ws "127.0.0.1:$wsport" -trace "$out/server-trace.jsonl" > "$out/server.log" 2>&1 &
srv=$!
trap 'kill $srv 2>/dev/null || true' EXIT
for _ in $(seq 50); do (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null && break; sleep 0.1; done
# One rack per transport: JSON lines over TCP (the headless regression) and protobuf over binary WebSocket.
for transport in tcp ws; do
  if [ $transport = ws ]; then link=(-ws "ws://127.0.0.1:$wsport/ws"); else link=(-addr "127.0.0.1:$port"); fi
  "$out/jclient" "${link[@]}" -room "demo-$transport" -name alice -trace "$out/alice-$transport.jsonl" > "$out/alice-$transport.txt" &
  a=$!
  # Bob connects only after alice holds seat 0, so seats (and therefore the trace) do not depend on a race.
  for _ in $(seq 100); do grep -q "seat 0" "$out/alice-$transport.txt" 2>/dev/null && break; sleep 0.1; done
  "$out/jclient" "${link[@]}" -room "demo-$transport" -name bob -trace "$out/bob-$transport.jsonl" > "$out/bob-$transport.txt" &
  b=$!
  wait $a
  wait $b
  cat "$out/alice-$transport.txt" "$out/bob-$transport.txt"
  # Both processes replayed every shot on their own engine; the traces must agree line for line except for the client name.
  diff <(sed 's/"client":"alice",//' "$out/alice-$transport.jsonl") <(sed 's/"client":"bob",//' "$out/bob-$transport.jsonl")
  echo "$transport match: $(wc -l < "$out/alice-$transport.jsonl") shots, traces identical"
done
# The same inputs over either transport give the same game.
cmp "$out/alice-tcp.jsonl" "$out/alice-ws.jsonl"
echo "tcp and ws matches identical; output in $out"
