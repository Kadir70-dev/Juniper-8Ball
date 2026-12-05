#!/usr/bin/env bash
# Juniper LAN test: starts the game server on this laptop, prints the address to type on the phone, and opens the desktop
# client. Everything stays on the local network: the server listens on this machine's interfaces only (no internet service,
# no port forwarding, nothing is uploaded).
#   ./start-lan-test.sh            server + desktop client (closing the client window stops the server)
#   ./start-lan-test.sh server     server only (Ctrl-C stops it)
#   ./start-lan-test.sh status     what the server has seen so far: seats, last accepted shot, digest, disconnects
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
port=${JUNIPER_PORT:-7778}
mkdir -p "$here/logs" "$here/data"
trace="$here/logs/server-trace.jsonl"

diag_file() { ls "$here"/data/laptop/godot/app_userdata/*/online_diag.txt 2>/dev/null | head -1; }

if [ "${1:-run}" = status ]; then
  [ -s "$trace" ] || { echo "No server trace yet ($trace). Start the test first."; exit 0; }
  echo "== seats (join and rejoin)";    grep -E '"ev":"(join|rejoin)"' "$trace" | tail -6
  echo "== last accepted shot";         grep '"ev":"shot_accepted"' "$trace" | tail -1
  echo "== rejected shots";             grep '"ev":"shot_rejected"' "$trace" | tail -3
  echo "== disconnects";                grep '"ev":"disconnect"' "$trace" | tail -3
  echo "== desktop client diagnostics"; d=$(diag_file); [ -n "$d" ] && cat "$d" || echo "(none yet)"
  exit 0
fi

# Private IPv4 addresses of this laptop (the phone must be on the same Wi-Fi as one of them).
# Virtual interfaces (Docker, VMs, containers, tunnels) are skipped: the phone can only reach a real Wi-Fi or Ethernet address.
mapfile -t ips < <(ip -4 -o addr show scope global 2>/dev/null | awk '{split($4,a,"/"); print $2, a[1]}' \
  | grep -vE '^(docker|br-|veth|virbr|lxc|cni|flannel|tun|tap|tailscale|wg|zt)' | awk '{print $2}' \
  | grep -E '^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)')
main_ip=$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p' | head -1)
[ -n "$main_ip" ] || main_ip=${ips[0]:-}

# The server listens on this laptop's network interfaces; without a router port forward it is reachable only from your own Wi-Fi.
"$here/bin/juniperd" -addr "" -ws "${JUNIPER_BIND:-0.0.0.0}:$port" -ping "${JUNIPER_PING:-10s}" -idle "${JUNIPER_IDLE:-30s}" -trace "$trace" > "$here/logs/server.log" 2>&1 &
server=$!
cleanup() { kill "$server" 2>/dev/null || true; wait "$server" 2>/dev/null || true; }
trap cleanup EXIT INT TERM
for _ in $(seq 50); do (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null && break; sleep 0.1; done
if ! kill -0 "$server" 2>/dev/null; then echo "The server did not start:"; cat "$here/logs/server.log"; exit 1; fi

echo "=============================================================="
echo " Juniper LAN test is running"
echo "=============================================================="
head -1 "$here/logs/server.log"
if [ -z "$main_ip" ]; then
  echo "!! No private network address found. Connect this laptop to the same Wi-Fi as the phone and run this again."
else
  echo
  echo " PHONE: open Juniper, tap the mode button (top bar) until it says Online,"
  echo "        type this in the 'Server' box:   $main_ip"
  echo "        (the full form also works:       ws://$main_ip:$port/ws)"
  echo "        then type the room code shown on the laptop and tap 'Join by code'."
  for ip in "${ips[@]}"; do
    [ "$ip" = "$main_ip" ] && continue
    echo "        other addresses of this laptop:  $ip   (use one on the phone's Wi-Fi network)"
  done
  if (exec 3<>"/dev/tcp/$main_ip/$port") 2>/dev/null; then
    echo
    echo " Self-check: the server answers on $main_ip:$port"
  else
    echo
    echo "!! Self-check failed: nothing answers on $main_ip:$port. Check the laptop firewall (Ubuntu: sudo ufw allow $port/tcp)."
  fi
fi
echo
echo " Laptop: in the game window choose Online, then Create room. The 4-letter room code is shown there."
echo " If anything fails: tap the room code at the top of the game (diagnostics), or run   $0 status"
echo " Logs: $here/logs/   (server-trace.jsonl = every accepted shot with its digest)"
echo "=============================================================="

if [ "${1:-run}" = server ] || [ -n "${JUNIPER_NO_CLIENT:-}" ]; then
  echo "Server only. Press Ctrl-C to stop."
  wait "$server"
  exit 0
fi
mkdir -p "$here/data/laptop"
# JUNIPER_ENGINE_ARGS and JUNIPER_CLIENT_ARGS are test hooks (extra Godot and game arguments); leave them unset for normal use.
# shellcheck disable=SC2086
# Godot looks for the native library (bin/libpool.so) relative to the working directory, so start it inside client/.
cd "$here/client"
XDG_DATA_HOME="$here/data/laptop" ./godot ${JUNIPER_ENGINE_ARGS:-} --main-pack game.pck -- --server="ws://127.0.0.1:$port/ws" ${JUNIPER_CLIENT_ARGS:-} > "$here/logs/client.log" 2>&1
echo "Desktop client closed; stopping the server."
