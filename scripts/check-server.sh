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
go build -o "$out/juniperd" ./cmd/juniperd
go build -o "$out/jclient" ./cmd/jclient
port=$((20000 + RANDOM % 20000))
"$out/juniperd" -addr "127.0.0.1:$port" > "$out/server.log" 2>&1 &
srv=$!
trap 'kill $srv 2>/dev/null || true' EXIT
for _ in $(seq 50); do (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null && break; sleep 0.1; done
"$out/jclient" -addr "127.0.0.1:$port" -room demo -name alice -trace "$out/alice.jsonl" > "$out/alice.txt" &
a=$!
# Bob connects only after alice holds seat 0, so seats (and therefore the trace) do not depend on a race.
for _ in $(seq 100); do grep -q "seat 0" "$out/alice.txt" 2>/dev/null && break; sleep 0.1; done
"$out/jclient" -addr "127.0.0.1:$port" -room demo -name bob -trace "$out/bob.jsonl" > "$out/bob.txt" &
b=$!
wait $a
wait $b
cat "$out/alice.txt" "$out/bob.txt"
# Both processes replayed every shot on their own engine; the traces must agree line for line except for the client name.
diff <(sed 's/"client":"alice",//' "$out/alice.jsonl") <(sed 's/"client":"bob",//' "$out/bob.jsonl")
echo "two-client match: $(wc -l < "$out/alice.jsonl") shots, traces identical, output in $out"
