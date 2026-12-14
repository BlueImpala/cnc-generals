#!/usr/bin/env bash
# Multiplayer soak test: a relay server plus a hosting and a joining game (both played by computer players
# through commands), repeated for several games in a row with simulated network delay.
#   tools/soak.sh [games=3] [delay=60] [port=9095] [fog=1]
# Prints one line per game (both sides' result, time, real time, peak memory) and fails if a game doesn't
# finish, the two sides disagree on the winner, or either log has a script error.
set -uo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT"
games=3; delay=60; port=9095; fog=1
for a in "$@"; do case "$a" in games=*) games=${a#*=};; delay=*) delay=${a#*=};; port=*) port=${a#*=};; fog=*) fog=${a#*=};; esac; done
out=$(mktemp -d)
"$GODOT" --headless --path "$ROOT" --script res://tools/relay_main.gd -- port=$port delay=$delay quiet > "$out/relay.log" 2>&1 &
relay=$!
trap 'kill $relay 2>/dev/null' EXIT
sleep 2
extra=""; [ "$fog" = "0" ] && extra="nofog"
fails=0
for g in $(seq 1 "$games"); do
  t0=$(date +%s)
  "$GODOT" --headless --path "$ROOT" -- nethost=ws://127.0.0.1:$port netai quit_on_end nomusic $extra > "$out/host$g.log" 2>&1 &
  host=$!
  sleep 3
  "$GODOT" --headless --path "$ROOT" -- netjoin=ws://127.0.0.1:$port netai quit_on_end nomusic $extra > "$out/guest$g.log" 2>&1 &
  guest=$!
  # A game is limited to 40 minutes of real time. Peak memory is sampled once a second.
  hmem=0; gmem=0
  for _ in $(seq 1 2400); do
    kill -0 $host 2>/dev/null || kill -0 $guest 2>/dev/null || break
    m=$(awk '/VmRSS/{print int($2/1024)}' /proc/$host/status 2>/dev/null || echo 0); [ "${m:-0}" -gt $hmem ] && hmem=$m
    m=$(awk '/VmRSS/{print int($2/1024)}' /proc/$guest/status 2>/dev/null || echo 0); [ "${m:-0}" -gt $gmem ] && gmem=$m
    sleep 1
  done
  kill $host $guest 2>/dev/null; wait $host $guest 2>/dev/null
  hr=$(grep -m1 "GAME OVER" "$out/host$g.log"); gr=$(grep -m1 "GAME OVER" "$out/guest$g.log")
  hw=$(sed -n 's/.*winner team \([0-9-]*\).*/\1/p' <<<"$hr"); gw=$(sed -n 's/.*winner team \([0-9-]*\).*/\1/p' <<<"$gr")
  errs=$(grep -hcE "SCRIPT ERROR|Parse Error|Invalid call|Invalid access" "$out/host$g.log" "$out/guest$g.log" | paste -sd+ | bc)
  status=ok
  if [ -z "$hr" ] || [ -z "$gr" ] || [ "$hw" != "$gw" ] || [ "$errs" != "0" ]; then status=FAIL; fails=$((fails + 1)); fi
  echo "SOAK game $g: $status | host: ${hr:-no result} | guest: ${gr:-no result} | errors $errs | real $(( $(date +%s) - t0 )) s | peak memory host $hmem MB, guest $gmem MB"
done
echo "SOAK logs in $out"
echo "SOAK $((games - fails)) of $games games ok"
[ $fails -eq 0 ]
