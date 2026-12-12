#!/usr/bin/env bash
# Install the tools this project needs into .tools/:
#   - Godot 4.5 (Linux x86_64 editor/runtime)
#   - Blender as a Python module (pip package "bpy") in a virtual env
# Optional: BPY_WHEEL=/path/to/bpy-*.whl to install from an already-downloaded wheel.
set -euo pipefail
source "$(dirname "$0")/env.sh"
mkdir -p "$TOOLS_DIR"

if [ ! -x "$GODOT" ]; then
  echo ">> Downloading Godot $GODOT_VERSION"
  url="https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip"
  curl -fL -o "$TOOLS_DIR/godot.zip" "$url"
  mkdir -p "$TOOLS_DIR/godot"
  unzip -qo "$TOOLS_DIR/godot.zip" -d "$TOOLS_DIR/godot"
  rm "$TOOLS_DIR/godot.zip"
  chmod +x "$GODOT"
fi
"$GODOT" --version

if [ ! -x "$BLENDER_PY" ]; then
  echo ">> Creating Python venv with Blender (bpy)"
  python3 -m venv "$TOOLS_DIR/venv"
  "$TOOLS_DIR/venv/bin/pip" install -q --upgrade pip
  "$TOOLS_DIR/venv/bin/pip" install -q "${BPY_WHEEL:-bpy}"
fi
"$BLENDER_PY" -c "import bpy; print('Blender', bpy.app.version_string)"
echo ">> Tools ready in $TOOLS_DIR"
