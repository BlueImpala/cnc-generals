#!/usr/bin/env bash
# Render a model gallery screenshot. Usage: tools/gallery.sh <section> [out.png]
# extra args after out.png go to the gallery (only=al_hq,al_hunter_tank zoom=0.6)
# RENDERER=vulkan renders with Forward+ (the desktop look); default opengl3 (Compatibility, the web look).
# section: units | buildings | props | units:alliance | buildings:federation ...
set -euo pipefail
source "$(dirname "$0")/env.sh"
SECTION="${1:-units}"
OUT="${2:-$ROOT/.screenshots/gallery_${SECTION//:/_}.png}"
TMP="$(mktemp -d)"
cd "$ROOT"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1
xvfb-run -a -s "-screen 0 1600x900x24" "$GODOT" --path "$ROOT" --rendering-driver "${RENDERER:-opengl3}" \
  --write-movie "$TMP/f.png" --fixed-fps 30 --quit-after 8 res://scenes/dev/model_gallery.tscn -- "$SECTION" "${@:3}" 2>&1 \
  | grep -E "ERROR|SCRIPT ERROR" || true
mkdir -p "$(dirname "$OUT")"
cp "$(ls "$TMP"/f*.png | tail -1)" "$OUT"
rm -rf "$TMP"
echo "$OUT"
