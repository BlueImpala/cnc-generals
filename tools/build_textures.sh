#!/usr/bin/env bash
# Regenerate the terrain textures (tools/textures/terrain_textures.py) and re-import them into Godot.
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT"
python3 tools/textures/terrain_textures.py
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1
echo ">> Terrain textures rebuilt and imported"
