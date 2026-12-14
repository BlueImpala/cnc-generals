#!/usr/bin/env bash
# Performance checks (Module 32).
#   tools/perf.sh sim [minutes=15] [map=four_corners] [fog=1] [level=hard]
#       headless simulation benchmark: a four-player computer game, time per 30 Hz step every game minute
#   tools/perf.sh desktop [frames=1800] [-- game options]
#       renders the game under a virtual display (RENDERER=opengl3 or vulkan) with `perflog`;
#       default options: a four-player computer game on Four Corners seen from above
#   tools/perf.sh web [seconds=90]
#       serves export/web and runs it in headless Chromium with `perflog`, printing the game's PERF lines
#       (needs tools/export.sh first)
# Numbers from the software renderers in a container only compare runs with each other; on a real GPU
# frame times are far lower.
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT"
mode="${1:-sim}"; shift || true
case "$mode" in
  sim)
    "$GODOT" --headless --path "$ROOT" --script res://tools/perf_sim.gd -- "$@" 2>&1 | grep -E "^SIM|ERROR" ;;
  desktop)
    frames=1800
    if [[ "${1:-}" == frames=* ]]; then frames=${1#*=}; shift; fi
    [ "${1:-}" == "--" ] && shift
    opts=("$@"); [ ${#opts[@]} -eq 0 ] && opts=(map=four_corners watch overview nomusic)
    xvfb-run -a -s "-screen 0 1600x900x24" "$GODOT" --path "$ROOT" --rendering-driver "${RENDERER:-opengl3}" \
      --quit-after "$frames" -- "${opts[@]}" perflog 2>&1 | grep --line-buffered -E "^PERF|ERROR|Using Device" ;;
  web)
    seconds=90
    if [[ "${1:-}" == seconds=* ]]; then seconds=${1#*=}; fi
    [ -f export/web/index.html ] || { echo "Run tools/export.sh first"; exit 1; }
    node "$ROOT/tools/web_perf.js" "$ROOT/export/web" "$seconds" ;;
  *) echo "usage: tools/perf.sh sim|desktop|web [options]"; exit 1 ;;
esac
