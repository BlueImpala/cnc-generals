#!/usr/bin/env bash
# Render the game under a virtual display and save frames.
# Usage: tools/screenshot.sh [out_dir] [frames] [scene] [-- game options...]
# RENDERER=opengl3 (default: Compatibility, the web look) or RENDERER=vulkan (Forward+, the desktop look;
# needs a Vulkan driver, e.g. `apt install mesa-vulkan-drivers` for software rendering).
set -euo pipefail
source "$(dirname "$0")/env.sh"
OUT="${1:-$ROOT/.screenshots}"
FRAMES="${2:-30}"
SCENE="${3:-}"
shift $(( $# < 3 ? $# : 3 ))
RENDERER="${RENDERER:-opengl3}"
mkdir -p "$OUT"
rm -f "$OUT"/frame*.png
cd "$ROOT"
xvfb-run -a -s "-screen 0 1600x900x24" "$GODOT" --path "$ROOT" --rendering-driver "$RENDERER" \
  --write-movie "$OUT/frame.png" --fixed-fps 30 --quit-after "$FRAMES" $SCENE "$@" 2>&1 \
  | grep -E "ERROR|SCRIPT ERROR|Done recording|Using Device" || true
ls "$OUT"/frame*.png | tail -1
