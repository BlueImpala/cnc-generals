#!/usr/bin/env bash
# Rebuild every 3D model from the Blender scripts in tools/blender/, then re-import into Godot.
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT"
"$BLENDER_PY" tools/blender/build_all.py "$@"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1
echo ">> Models rebuilt and imported"
