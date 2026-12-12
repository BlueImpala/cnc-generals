#!/usr/bin/env bash
# Render the game under a virtual display and save frames.
# Usage: tools/screenshot.sh [out_dir] [frames] [scene]
set -euo pipefail
source "$(dirname "$0")/env.sh"
OUT="${1:-$ROOT/.screenshots}"
FRAMES="${2:-30}"
SCENE="${3:-}"
mkdir -p "$OUT"
rm -f "$OUT"/frame*.png
cd "$ROOT"
xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --path "$ROOT" --rendering-driver opengl3 \
  --write-movie "$OUT/frame.png" --fixed-fps 30 --quit-after "$FRAMES" $SCENE 2>&1 \
  | grep -E "ERROR|SCRIPT ERROR|Done recording" || true
ls "$OUT"/frame*.png | tail -1
